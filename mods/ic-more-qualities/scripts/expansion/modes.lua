-- Production modes of assembling machines and furnaces: normal / careful / precise.
-- A machine in a mode is its hidden twin (prototypes/mode-twins.lua): crafting speed / 5 or / 20 and power x5 or
-- x20, so the engine itself runs every operation slower at any machine speed. A switch replaces the machine in
-- place by engine fast replace. Recipe, in-flight work, inventories, modules, wires and circuit settings
-- rely on the engine transfer; never replay their contents over the live replacement. Fluid segment contents
-- and temperature are restored explicitly: 2.1 can drop them during fast replacement. Health, last user,
-- the finished counter and script flags are copied here.
-- The quality-module boost of a mode is a hidden beacon on the machine with weighted quality modules, tuned every
-- REFRESH ticks (and when the window is open, closed or settings are pasted) so that the engine roll has the
-- chance of `boost` independent native rolls (rules.boosted_chance). The defect decision of an operation
-- (careful: +4 control levels, precise: none) stays in scripts/defects/crafter.lua.
-- A switch to a weaker mode during an operation decides it again by the new mode (a boosted result is kept
-- with the share of the weaker chance, the defect roll is repeated); a switch to a stronger mode helps only
-- from the next operation on, so a mode cannot be held for a moment to improve one operation.
local names = require("scripts.expansion.names")
local rules = require("scripts.expansion.rules")
local wheel = require("scripts.wheel")
local stats = require("scripts.stats")
local fluids = require("scripts.expansion.mode-fluids")

local M = {}
M.types = {["assembling-machine"] = true, furnace = true}
M.VERSION = 2
M.REFRESH = 90 -- the beacon follows modules, beacons and the recipe quality this often

-- Set by control.lua: recipe(name) -> compiled recipe info (scripts/defects/compiled.lua), no_quality() ->
-- recipes without quality (allow_quality = false), quality_everywhere.
M.context = {}
-- Set by control.lua: on_tracked(new_entity, old_unit_number, keep) of the defect scheduler, for the machines
-- that a migration replaces.
M.on_tracked = nil

local STRENGTH = {}
for index, name in ipairs(rules.mode_order) do STRENGTH[name] = index end

local split_cache, eligible_names, boost_names, no_mode, twin_list = {}, {}, {}, nil, nil
function M.reset_cache() split_cache, eligible_names, boost_names, no_mode, twin_list = {}, {}, {}, nil, nil end

-- {base, mode} of a twin name, nil for any other name.
function M.split(name)
    local cached = split_cache[name]
    if cached == nil then
        cached = false
        for _, mode in ipairs(rules.mode_order) do
            local suffix = names.mode_twin_suffix[mode]
            if suffix and #name > #suffix and name:sub(-#suffix) == suffix then
                local base = name:sub(1, -#suffix - 1)
                if prototypes.entity[base] and prototypes.entity[name] then cached = {base = base, mode = mode} end
            end
        end
        split_cache[name] = cached
    end
    return cached or nil
end

function M.base_name(name)
    local split = M.split(name)
    return split and split.base or name
end

-- Mode of a machine prototype name: "normal" for any machine that is not a twin.
function M.mode_of_name(name)
    local split = M.split(name)
    return split and split.mode or "normal"
end

-- Mode definition of a machine prototype name (nil for normal), for the defect scheduler.
function M.definition_of_name(name)
    local split = M.split(name)
    return split and rules.modes[split.mode] or nil
end

function M.twin_name(base, mode)
    if mode == "normal" then return base end
    local suffix = names.mode_twin_suffix[mode]
    local name = suffix and base .. suffix
    return name and prototypes.entity[name] and name or nil
end

-- Every twin prototype name (surface searches at a configuration change).
function M.twin_names()
    if not twin_list then
        twin_list = {}
        for name in pairs(prototypes.get_entity_filtered({{filter = "type", type = {"assembling-machine", "furnace"}}})) do
            if M.split(name) then twin_list[#twin_list + 1] = name end
        end
        table.sort(twin_list)
    end
    return twin_list
end

-- Machines that can never produce an item and construction sites (prototypes/expansion-final.lua).
local function excluded(name)
    if not no_mode then
        local mod_data = prototypes.mod_data and prototypes.mod_data[names.mod_data]
        no_mode = mod_data and mod_data.data.no_mode or {}
    end
    return no_mode[name] == true
end

-- Player-placeable assembling machines and furnaces that can produce items and have twins (also the twins
-- themselves), except the workshop and Creative Mod.
function M.eligible(entity)
    if not (entity and entity.valid and M.types[entity.type] and entity.unit_number) then return false end
    local name = entity.name
    local result = eligible_names[name]
    if result == nil then
        local base = M.base_name(name)
        local prototype = prototypes.entity[base]
        local items = prototype and prototype.items_to_place_this
        result = base ~= names.workshop and items ~= nil and #items > 0 and not base:find("^creative%-mod")
            and not excluded(base) and M.twin_name(base, "careful") ~= nil and M.twin_name(base, "precise") ~= nil
        eligible_names[name] = result
    end
    return result
end

function M.mode_name(entity)
    if not (entity and entity.valid) then return "normal" end
    return M.mode_of_name(entity.name)
end

-- Can the machine take a quality effect from a beacon?
local function can_boost(entity)
    local name = entity.name
    local result = boost_names[name]
    if result == nil then
        local prototype = entity.prototype
        local allowed = prototype.allowed_effects
        local receiver = prototype.effect_receiver
        result = allowed ~= nil and allowed.quality == true and not (receiver and receiver.uses_beacon_effects == false)
        boost_names[name] = result
    end
    return result
end

function M.state()
    local s = storage.ic_modes
    if not s then
        s = {records = {}, buckets = {}, version = M.VERSION}
        storage.ic_modes = s
    end
    return s
end

local function destroy_indicator(record)
    if record.render then
        local object = rendering.get_object_by_id(record.render)
        if object and object.valid then object.destroy() end
        record.render = nil
    end
end

local function draw_indicator(record)
    destroy_indicator(record)
    local entity = record.entity
    local box = entity.prototype.selection_box
    local object = rendering.draw_sprite({
        sprite = "ic-mode-" .. record.mode,
        target = {entity = entity, offset = {box.left_top.x + 0.45, box.left_top.y + 0.45}},
        surface = entity.surface,
        only_in_alt_mode = true,
        x_scale = 0.45, y_scale = 0.45,
        render_layer = "entity-info-icon-above",
    })
    record.render = object and object.id
end

local function destroy_beacon(record)
    local beacon = record.beacon
    if beacon and beacon.valid then beacon.destroy() end
    record.beacon, record.bits = nil, 0
end

-- Quality effect of the machine without its mode beacon (modules, player beacons), to four decimals (the
-- resolution of effects in Factorio 2.1).
function M.native_quality_effect(entity)
    local effects = entity and entity.valid and entity.effects
    local total = effects and effects.quality or 0
    local s = storage.ic_modes
    local record = s and entity.unit_number and s.records[entity.unit_number]
    local beacon = record and record.beacon
    if beacon and beacon.valid then
        local own = beacon.effects
        total = total - (own and own.quality or 0)
    end
    return math.floor(total * 10000 + 0.5) / 10000
end

-- The recipe and its quality the machine works on now (a furnace: also the previous one).
local function current_recipe(entity)
    local recipe, quality = entity.get_recipe()
    if recipe then return recipe.name, quality end
    if entity.type == "furnace" then
        local previous = entity.previous_recipe
        if previous then
            local name = previous.name
            if type(name) ~= "string" then name = name and name.name end
            local q = previous.quality
            if type(q) == "string" then q = prototypes.quality[q] end
            if name and prototypes.recipe[name] then return name, q end
        end
    end
end
M.current_recipe = current_recipe

-- Native upgrade chance of the machine's next operation and whether the mode boost applies to it.
local function native_chance(entity)
    if not can_boost(entity) then return nil end
    local name, quality = current_recipe(entity)
    if not (name and quality) then return nil end
    local ctx = M.context
    local no_quality = ctx.no_quality and ctx.no_quality()
    if no_quality and no_quality[name] then return nil end
    if quality.name:find("^ic%-defect%-") then return nil end
    -- Recycling never gets the boost (a recycler loop would multiply it), nor results that become standard.
    local info = ctx.recipe and ctx.recipe(name)
    if not info or info.recycling or not (info.all_finished or ctx.quality_everywhere) then return nil end
    local probability = quality.next and quality.next_probability or 0
    if probability <= 0 then return nil end
    local effect = M.native_quality_effect(entity)
    if effect <= 0 then return nil end
    return math.min(1, effect * probability), probability, effect
end

-- Beacon effect in thousandths (the weights of the mode modules, prototypes/mode-twins.lua) for a mode: the
-- engine chance (native effect + beacon) x next_probability equals rules.boosted_chance(native chance, boost).
local function target_bits(entity, mode)
    local definition = rules.modes[mode]
    if not (definition and definition.boost > 1) then return 0 end
    local chance, probability, effect = native_chance(entity)
    if not chance or chance >= 1 then return 0 end
    local wanted = rules.boosted_chance(chance, definition.boost) / probability - effect
    return math.max(0, math.min(2 ^ names.mode_module_count - 1, math.floor(wanted * 1000 + 0.5)))
end

local function set_bits(record, bits)
    local entity = record.entity
    local beacon = record.beacon
    if bits <= 0 then
        if beacon then destroy_beacon(record) end
        return
    end
    if not (beacon and beacon.valid) then
        beacon = entity.surface.create_entity({name = names.mode_beacon, position = entity.position, force = entity.force,
            raise_built = false, create_build_effect_smoke = false})
        if not beacon then return end
        beacon.destructible = false
        record.beacon, record.bits = beacon, 0
    end
    -- An offset footprint or a script-created overlap must not give the
    -- owner's private bonus to another machine.
    local receivers = beacon.get_beacon_effect_receivers()
    if #receivers ~= 1 or receivers[1] ~= entity then destroy_beacon(record); return end
    if record.bits == bits then return end
    local inventory = beacon.get_module_inventory()
    if not inventory then destroy_beacon(record); return end
    inventory.clear()
    local rest = bits
    for index = 1, names.mode_module_count do
        if rest % 2 == 1 and inventory.insert({name = names.mode_module_prefix .. index, count = 1}) ~= 1 then
            destroy_beacon(record)
            return
        end
        rest = math.floor(rest / 2)
    end
    record.bits = bits
end

-- Operations done in a mode (panel counters): the finished counter since the last look.
local function count_operations(record)
    local entity = record.entity
    local finished = entity.products_finished
    local done = finished - (record.finished or finished)
    if done > 0 then stats.add(entity.force.index, "mode." .. record.mode, done) end
    if record.origin and (finished ~= record.origin.finished or not entity.is_crafting()) then record.origin = nil end
    record.finished = finished
end

-- Looks at a moded machine: operations, beacon position and modules. Returns false when the record is gone.
function M.refresh(record)
    local entity = record.entity
    if not entity.valid then
        -- The scheduler may see the loss before on_object_destroyed does.
        if M.on_lost then M.on_lost("mode", record) end
        M.forget(record.id)
        return false
    end
    -- Keep the replacement key while the old entity is still readable. A cached
    -- position is not authority to replace an unrelated machine on that tile.
    local position = entity.position
    if not record.position or record.position.x ~= position.x or record.position.y ~= position.y then
        record.position = position
    end
    record.world, record.surface_index, record.force_index = entity.surface, entity.surface_index, entity.force.index
    record.group = record.group or entity.prototype.fast_replaceable_group
    count_operations(record)
    local beacon = record.beacon
    if record.pending_revert then return true end
    if beacon and beacon.valid then
        local a = beacon.position
        if beacon.surface ~= entity.surface or beacon.force ~= entity.force
            or a.x ~= position.x or a.y ~= position.y then
            -- Recreate rather than leaving a bonus on the old tile after a refused teleport.
            destroy_beacon(record)
        end
    end
    set_bits(record, target_bits(entity, record.mode))
    return true
end

-- Looks at the machine now if it is in a mode (window opened or closed, settings pasted, teleported).
function M.wake(entity)
    local s = storage.ic_modes
    local record = s and entity and entity.valid and entity.unit_number and s.records[entity.unit_number]
    if record then M.refresh(record) end
end

-- Register before attempting automatic reversion. A protected or marked
-- twin remains owned until the engine can actually replace it.
local function register(entity, pending)
    if not (entity and entity.valid and entity.unit_number) then return nil end
    local split = M.split(entity.name)
    if not split then return nil end
    local s = M.state()
    local id = entity.unit_number
    local record = s.records[id]
    if record and record.entity.valid then return record end
    record = {id = id, entity = entity, mode = split.mode, finished = entity.products_finished, bits = 0,
        pending_revert = pending or nil}
    s.records[id] = record
    script.register_on_object_destroyed(entity)
    if not pending then
        draw_indicator(record)
        M.refresh(record)
    end
    wheel.add(s.buckets, record, game.tick + (pending and 1 or M.REFRESH))
    return record
end

function M.adopt(entity)
    return register(entity, not M.eligible(entity))
end

function M.defer_revert(entity)
    if entity and entity.valid and M.types[entity.type] and M.split(entity.name) then
        local record = register(entity, true)
        if record then record.pending_revert = true end
    end
end

function M.forget(id)
    local s = storage.ic_modes
    local record = s and s.records[id]
    if not record then return end
    destroy_indicator(record)
    destroy_beacon(record)
    if record.interface and record.interface.valid then record.interface.destroy() end -- layout 1
    s.records[id] = nil
end

-- Script flags of a machine that a replacement does not carry.
local FLAGS = {"destructible", "minable_flag", "operable", "rotatable", "disabled_by_script"}

-- Replaces `entity` by the machine `target` of the same group. Returns the new entity or nil.
local function swap(entity, target, from_mode, to_mode)
    local s = storage.ic_modes
    local old_id = entity.unit_number
    local record = s and s.records[old_id]
    local viewers = {}
    for _, player in pairs(game.connected_players) do
        if player.opened == entity then viewers[#viewers + 1] = {player = player, force = player.force} end
    end
    -- Upgrading a running craft cannot improve it. In particular I -> III -> I
    -- must not thin an ordinary roll or reroll its defect a second time.
    if record then count_operations(record) end
    local origin, reroll
    local effective = from_mode
    if entity.is_crafting() then
        local recipe, quality = current_recipe(entity)
        local prior = record and record.origin
        if recipe and quality then
            if prior and prior.recipe == recipe and prior.quality == quality.name
                and prior.finished == entity.products_finished then effective = prior.mode end
            if STRENGTH[to_mode] > STRENGTH[effective] then
                origin = {recipe = recipe, quality = quality.name, mode = effective, finished = entity.products_finished}
            elseif STRENGTH[to_mode] < STRENGTH[effective] and record and (record.bits or 0) > 0 then
                local result = entity.result_quality
                if result and result.level > quality.level and not result.name:find("^ic%-defect%-") then
                    local chance = native_chance(entity)
                    if chance then
                        local before = rules.boosted_chance(chance, rules.modes[effective].boost)
                        local after = rules.boosted_chance(chance, rules.modes[to_mode].boost)
                        if before > after then reroll = {keep = after / before, quality = quality.name} end
                    end
                end
            end
        end
    end
    local weaker = STRENGTH[to_mode] < STRENGTH[effective]
    local surface, position = entity.surface, entity.position
    local health, last_user, finished = entity.health, entity.last_user, entity.products_finished
    local fluid_state = fluids.capture(entity)
    local flags = {}
    for _, key in ipairs(FLAGS) do flags[key] = entity[key] end
    local new = surface.create_entity({name = target, position = position, direction = entity.direction,
        quality = entity.quality, force = entity.force, mirror = entity.mirroring, fast_replace = true, spill = false,
        raise_built = false, create_build_effect_smoke = false})
    if not (new and new.valid and not entity.valid) then
        -- Not replaced (no common fast-replaceable group): undo; a twin keeps its record.
        if new and new.valid and entity.valid and new ~= entity then new.destroy() end
        if record and not entity.valid then M.forget(old_id) end
        return nil
    end
    if record then M.forget(old_id) end
    local restored = fluids.restore(new, fluid_state)
    if health then new.health = health end
    if last_user then new.last_user = last_user end
    new.products_finished = finished
    for _, key in ipairs(FLAGS) do
        if new[key] ~= flags[key] then new[key] = flags[key] end
    end
    if reroll and new.is_crafting() and math.random() >= reroll.keep then new.result_quality = reroll.quality end
    return new, old_id, not weaker, origin, restored, viewers
end

-- Writing opened raises on_gui_opened synchronously. Finish transferring the
-- craft decision and mode record before a listener can replace the twin again.
local function publish(entity, viewers)
    if not entity.valid then return end
    if M.on_swapped then M.on_swapped(entity) end
    if not entity.valid then return end -- a compound helper's build listener can remove its base
    local force, surface = entity.force, entity.surface
    for _, view in ipairs(viewers) do
        if not entity.valid or entity.force ~= force or entity.surface ~= surface then return end
        local player = view.player
        if player.valid and player.connected and player.force == view.force and not player.opened then
            player.opened = entity
        end
    end
end

-- Sets the mode of a machine. on_tracked(new_entity, old_unit_number, keep_decision): the defect scheduler
-- follows the replacement. Returns the machine (the same, or its replacement) or nil and a reason.
function M.set(entity, mode, on_tracked)
    if not M.eligible(entity) then return nil, "not-eligible" end
    if not rules.modes[mode] then mode = "normal" end
    local current = M.mode_name(entity)
    if current == mode then
        if mode ~= "normal" then
            local record = M.adopt(entity)
            if record then M.refresh(record) end
        end
        return entity
    end
    if entity.to_be_deconstructed() or entity.to_be_upgraded() then return nil, "marked" end
    -- The engine refuses fast replacement when a script forbids mining. Keep its protection and record intact.
    if not entity.minable_flag then return nil, "protected" end
    local target = M.twin_name(M.base_name(entity.name), mode)
    if not target then return nil, "no-twin" end
    local new, old_id, keep, origin, restored, viewers = swap(entity, target, current, mode)
    if not new then return nil, "failed" end
    if mode ~= "normal" then
        local record = M.adopt(new)
        if record and origin and new.is_crafting() then record.origin = origin end
    end
    if on_tracked then on_tracked(new, old_id, keep) end
    publish(new, viewers)
    if not new.valid then return nil, "failed" end
    -- A committed replacement cannot safely be retried if a segment refused restoration.
    return new, not restored and "fluid" or nil
end

function M.on_tick(tick, disabled)
    local s = storage.ic_modes
    if not s then return end
    -- An older save loaded without a configuration change (same mod version): migrate now.
    if s.version ~= M.VERSION or not s.buckets then
        M.rescan(disabled)
        return
    end
    local buckets = s.buckets
    if not buckets then return end
    local bucket = wheel.take(buckets, tick)
    if not bucket then return end
    local records = s.records
    for index = 1, #bucket do
        local record = records[bucket[index]]
        if record and record.due == tick then
            if disabled or record.pending_revert or (record.entity.valid and not M.eligible(record.entity)) then
                M.revert(record, disabled)
                if records[record.id] == record then wheel.add(buckets, record, tick + M.REFRESH) end
            elseif M.refresh(record) then
                wheel.add(buckets, record, tick + M.REFRESH)
            end
        end
    end
    wheel.release(bucket)
end

-- A twin of a machine that lost its modes (recyclers since 2026-11-02, a save loaded without a configuration
-- change, or a twin built from an older ghost) goes back to the original machine; the defect scheduler follows.
function M.revert(record, disabled)
    local entity = record.entity
    local split = entity and entity.valid and M.split(entity.name)
    if not split then M.forget(record.id); return end
    record.pending_revert = true
    if entity.minable_flag and not entity.to_be_deconstructed() and not entity.to_be_upgraded() then
        local new, old_id, keep, _, restored, viewers = swap(entity, split.base, split.mode, "normal")
        if new then
            if not disabled and M.on_tracked then M.on_tracked(new, old_id, keep) end
            publish(new, viewers)
            -- The original twin is gone. Never reschedule a committed swap.
            return new.valid and new or nil, not restored and "fluid" or nil
        end
    end
    -- Never boost a retired mode while waiting for the next retry.
    destroy_beacon(record)
    if disabled then destroy_indicator(record) end
end

-- Entity counts cover all forces and surfaces. A positive count keeps the original per-surface searches.
local function has_mode_entities(wanted)
    for _, force in pairs(game.forces) do
        for _, name in ipairs(wanted) do
            if force.get_entity_count(name) > 0 then return true end
        end
    end
    return false
end


-- Configuration change with defects on. Layout 1 (until 2026-11-02: the machine slowed by script with a hidden
-- power interface) becomes twins; twins that lost their modes go back to the original; every twin on the map
-- gets a record; beacons of no record (a cloned area, a lost record) go.
function M.rescan(disabled)
    M.reset_cache()
    local s = storage.ic_modes
    local old = nil
    if s and s.version ~= M.VERSION then
        old = s.records or {}
        s = nil
        storage.ic_modes = nil
    end
    s = M.state()
    if old then
        local ids = {}
        for id in pairs(old) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local record = old[id]
            if record.render then
                local object = rendering.get_object_by_id(record.render)
                if object and object.valid then object.destroy() end
            end
            if record.interface and record.interface.valid then record.interface.destroy() end
            local entity = record.entity
            if not disabled and entity and entity.valid and record.mode and record.mode ~= "normal" and rules.modes[record.mode] then
                M.set(entity, record.mode, M.on_tracked)
            end
        end
    end
    local own, ids = {}, {}
    s.buckets = {}
    for id, record in pairs(s.records) do
        if not (record.entity and record.entity.valid and M.split(record.entity.name)) then
            M.forget(id)
        else
            local beacon = record.beacon
            if beacon and beacon.valid then own[beacon.unit_number] = true end
        end
    end
    -- Discover twins without records too. Remove orphan effects before sampling
    -- native chance, even if the last visible twin prototype disappeared.
    local wanted = {}
    if prototypes.entity[names.mode_beacon] then wanted[1] = names.mode_beacon end
    for _, name in ipairs(M.twin_names()) do wanted[#wanted + 1] = name end
    if #wanted > 0 and has_mode_entities(wanted) then
        for _, surface in pairs(game.surfaces) do
            for _, entity in pairs(surface.find_entities_filtered({name = wanted})) do
                if entity.name == names.mode_beacon then
                    if not own[entity.unit_number] then entity.destroy() end
                else
                    register(entity, true)
                end
            end
        end
    end
    for id in pairs(s.records) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local record = s.records[id]
        if record then
            local entity = record.entity
            if disabled or not M.eligible(entity) then
                M.revert(record, disabled)
            else
                record.pending_revert, record.bits = nil, nil
                if not (record.render and rendering.get_object_by_id(record.render)) then draw_indicator(record) end
                M.refresh(record)
            end
        end
    end
    s.buckets = wheel.spread(s.records, game.tick, M.REFRESH)
    if disabled and not next(s.records) then storage.ic_modes = nil end
end

function M.revert_all()
    M.rescan(true)
end

return M
