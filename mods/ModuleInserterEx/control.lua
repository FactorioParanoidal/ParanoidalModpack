local gui = require("__flib__.gui")
local flib_table = require("__flib__.table")

local mi_gui = require("scripts.gui")
local types = require("scripts.types")
local util = require("scripts.util")

local control = {}

--- @param e GuiEventData|EventData|EventData.on_mod_item_opened|EventData.CustomInputEvent|EventData.on_lua_shortcut
--- @return MiEventInfo
local function make_event_info(e)
    return {
        event = e,
        player = game.get_player(e.player_index),
        pdata = storage._pdata[e.player_index],
    }
end

local function get_module_inserter(e)
    local player = game.get_player(e.player_index)
    if not player then return end
    if not player.clear_cursor() then return end
    local cursor = player.cursor_stack
    if cursor then cursor.set_stack({ name = "module-inserter-ex" }) end
end

--- @param player LuaPlayer
--- @return boolean is_holding true if the player currently has the module inserter selection tool in cursor
local function player_is_holding_module_inserter(player)
    if not player then return false end
    if not player.cursor_stack then return false end
    if not player.cursor_stack.valid_for_read then return false end
    return player.cursor_stack.name == "module-inserter-ex"
end

--- @param e MiEventInfo
--- @param cycleNext boolean true to go to next preset, false for previous
local function cycle_active_preset(e, cycleNext)
    -- Only activate if the config window is open, or the player is holding the inserter
    if not mi_gui.window_is_open(e) and not player_is_holding_module_inserter(e.player) then
        return
    end
    for i, preset in pairs(e.pdata.saved_presets) do
        if preset == e.pdata.active_config then
            local new_preset
            if cycleNext then
                if i == #e.pdata.saved_presets then
                    new_preset = e.pdata.saved_presets[1]
                else
                    new_preset = e.pdata.saved_presets[i + 1]
                end
            else
                if i == 1 then
                    new_preset = e.pdata.saved_presets[#e.pdata.saved_presets]
                else
                    new_preset = e.pdata.saved_presets[i - 1]
                end
            end

            mi_gui.update_active_preset(e.player, e.pdata, new_preset, not mi_gui.window_is_open(e))
            break
        end
    end
end

local tick_registered = false
local function update_on_tick_listener()
    local needed = not not (storage.delayed_work and storage.delayed_work[1])
    if needed ~= tick_registered then
        -- Keep the next-tick/FIFO budget, without re-registering each active step.
        script.on_nth_tick(1, needed and control.delayed_creation or nil)
        tick_registered = needed
    end
end

-- A true result skips the target; false reports rejected alternatives. Only
-- the queued caller owns a snapshot, result messages and a per-job cache.
local function resolve_modules(name, recipe, preset, slots)
    local set = util.find_module_set_to_use_for_entity(name, recipe, preset, slots)
    if set == true then return true end
    return util.choose_module_config_from_set(name, recipe, set, slots)
end

local function service_target(work, entity, key)
    if not entity.valid or entity.type == "tile-ghost" then return end
    if work.force and (not work.force.valid or entity.force ~= work.force) then return end
    local surface = work.surface or (work.target_surfaces and work.target_surfaces[key])
    if surface and (not surface.valid or entity.surface ~= surface) then return end
    local name = util.convert_entity_name(util.get_entity_name(entity))
    if not storage.name_to_slot_count[name] then return end
    local slots = util.entity_slots(entity)
    if slots == 0 then return end
    local recipe = util.recipe_pair_from_entity(entity)
    local key = slots .. ":" .. #name .. ":" .. name
    if recipe then key = key .. ":" .. #recipe.name .. ":" .. recipe.name .. ":" .. recipe.quality end
    local config = work.entity_recipe_to_config_cache[key]
    local messages
    if config == nil then
        config, messages = resolve_modules(name, recipe, work.preset, slots)
        work.entity_recipe_to_config_cache[key] = config
    end
    if config == true then return end
    if config then util.create_request_proxy(entity, config --[[@as ModuleConfig]], true) end
    if messages then
        for k, v in pairs(messages) do work.result_messages[k] = v end
    end
end

-- Only used for repeated selections; a job never acquires new target slots. Dropped
-- on completion/config change, rebuilt on demand from the remaining keys after load.
local target_keys = {}
-- The first remaining key of the head job. A later selection can remove it,
-- but never inserts targets into this job. After load, restart at the first live key.
local next_target

function control.delayed_creation(e)
    local work_data = storage.delayed_work[1]
    if work_data then
        local remaining = settings.global["module-inserter-ex-proxies-per-tick"].value
        local entities = work_data.entities
        local key = next_target
        if key == nil or not entities[key] then key = next(entities) end
        while key ~= nil do
            local entity = entities[key]
            local following = next(entities, key) -- never call next with a deleted key
            entities[key] = nil
            service_target(work_data, entity, key)
            if work_data.target_surfaces then work_data.target_surfaces[key] = nil end
            key = following
            if key ~= nil and not entities[key] then key = next(entities) end
            remaining = remaining - 1 -- skipped/invalid targets consume a visit too
            if remaining == 0 then break end
        end
        next_target = key
        if key == nil then
            if work_data.player_index ~= 0 and next(work_data.result_messages) then
                local player = game.players[work_data.player_index]
                if player then
                    for _, message in pairs(work_data.result_messages) do player.print(message) end
                end
            end
            target_keys[work_data] = nil
            table.remove(storage.delayed_work, 1)
        end
    end
    update_on_tick_listener()
end

-- A later selection supersedes queued intent for those entities only, not for the
-- unaffected part of an older selection (including jobs saved across a reload).
local function scan_targets(work, numbers, unnumbered)
    local index = {size = 0}
    for key, entity in pairs(work.entities) do
        if entity.valid then
            local number = entity.unit_number
            if number then
                if numbers[number] then work.entities[key] = nil
                else
                    local slot = index[number]
                    if not slot then index[number] = key; index.size = index.size + 1
                    elseif type(slot) == "table" then slot[#slot + 1] = key
                    else index[number] = {slot, key} end -- duplicate in a saved job
                end
            else
                for _, target in ipairs(unnumbered) do
                    if target == entity then work.entities[key] = nil; break end
                end
            end
        end
    end
    target_keys[work] = index
end

local function discard_live(entities, key)
    -- A slot may already have run, or its entity may have become invalid since indexing.
    local entity = entities[key]
    if entity and entity.valid then entities[key] = nil end
end

local function discard_older_targets(entities)
    if not storage.delayed_work[1] then return end
    local numbers, unnumbered, count = {}, {}, 0
    for _, entity in pairs(entities) do
        if entity.valid then
            local number = entity.unit_number
            if not number then unnumbered[#unnumbered + 1] = entity
            elseif not numbers[number] then numbers[number] = true; count = count + 1 end
        end
    end
    if count == 0 and not unnumbered[1] then return end
    for _, work in ipairs(storage.delayed_work) do
        local index = target_keys[work]
        if not index or unnumbered[1] then
            scan_targets(work, numbers, unnumbered) -- LuaObject equality, not table-key identity
        else
            -- Probe the smaller numbered set. Never compact the sparse job or change its order.
            local small = count <= index.size and numbers or index
            for number in pairs(small) do
                local slot = index[number]
                if numbers[number] and slot then
                    if type(slot) == "table" then
                        for _, key in ipairs(slot) do discard_live(work.entities, key) end
                    else discard_live(work.entities, slot) end
                    index[number] = nil; index.size = index.size - 1
                end
            end
        end
    end
end

-- A selection may have been forwarded after another handler moved a target.
-- Only admitted targets may supersede an earlier selection. Remote lists may
-- span worlds; bind each slot to its original surface without reordering it.
local function first_remote_target(seen, entity)
    local number = entity.unit_number
    if number then
        if seen[number] then return false end
        seen[number] = true
    else
        -- LuaObject wrappers can compare equal without being the same table key.
        local other = seen.unnumbered or {}
        for _, previous in ipairs(other) do if previous == entity then return false end end
        other[#other + 1] = entity
        seen.unnumbered = other
    end
    return true
end

local function selection(force, surface, candidates)
    local entities, surfaces = {}, not surface and {} or nil
    local seen = not surface and {} or nil -- native area selections already contain unique targets
    for _, entity in pairs(candidates) do
        if entity and entity.valid and entity.force == force and (not surface or entity.surface == surface)
            and util.inventory_defines_map[util.get_entity_type(entity)] and (not seen or first_remote_target(seen, entity)) then
            entities[#entities + 1] = entity
            if surfaces then surfaces[#entities] = entity.surface end
        end
    end
    return entities, surfaces
end

local function add_work_data(player, preset, candidates, surface)
    if not preset or not next(candidates) then return end
    local entities, surfaces = selection(player.force, surface, candidates)
    if not entities[1] then return end
    discard_older_targets(entities)
    --- @type DelayedWorkData
    local work_data = {
        -- GUI edits after dispatch must not change the remaining queued targets.
        preset = flib_table.deep_copy(preset),
        entities = entities,
        player_index = player.index,
        force = player.force,
        surface = surface,
        target_surfaces = surfaces,
        clear = false,
        result_messages = {},
        entity_recipe_to_config_cache = {},
    }
    table.insert(storage.delayed_work, work_data)
    update_on_tick_listener()
end

---@param e EventData.on_player_selected_area
local function on_player_selected_area(e)
    local player_index = e.player_index
    if e.item ~= "module-inserter-ex" or not player_index then return end
    local player = game.get_player(player_index)
    if not player then return end
    local pdata = storage._pdata[player_index]
    local preset = pdata.active_config
    if not preset then
        player.print({ "module-inserter-ex-config-not-set" })
        return
    end
    add_work_data(player, preset, e.entities, e.surface)
end

local function clear_selection(e, remove_installed)
    if e.item ~= "module-inserter-ex" or not e.player_index then return end
    local player, surface = game.get_player(e.player_index), e.surface
    if not (player and player.valid and surface and surface.valid) then return end
    local force = player.force
    local entities = selection(force, surface, e.entities)
    discard_older_targets(entities)
    local empty_config = types.make_module_config()
    for _, entity in ipairs(entities) do
        -- Creating a removal proxy raises a synchronous build event.
        if not (player.valid and force.valid and surface.valid and player.force == force) then return end
        if entity.valid and entity.force == force and entity.surface == surface then
            util.create_request_proxy(entity, empty_config, remove_installed)
        end
    end
end

local function on_player_alt_selected_area(e) clear_selection(e, false) end
local function on_player_reverse_selected_area(e) clear_selection(e, true) end

---@param prototype LuaEntityPrototype
local function is_ignored_entity(prototype)
    if prototype.name:match("^se-.*-spaced$") then
        -- "grounded" entities from SE get special handling, so we ignore them here
        -- and when applying modules automatically treat them as the non-grounded type
        -- there is also at least one "spaced" entitiy that accepts different modules
        -- so we will keep it as an option for the player to set differently
        return false
    end
    if prototype.hidden then return true end
    return false
end

local function create_lookup_tables()
    storage.type_to_slot_bonus = nil -- superseded by the prototype's quality-aware inventory size
    storage.name_to_slot_count = {}
    storage.module_entities = {}
    storage.min_slot_count = 0
    storage.max_slot_count = 0

    for name, prototype in pairs(prototypes.entity) do
        -- Unsupported prototypes can return nil. Only ask for a module
        -- inventory on types the request writer can address.
        if util.inventory_defines_map[prototype.type] and not is_ignored_entity(prototype) then
            local min_slots, max_slots = math.huge, 0
            local function include(size)
                if size and size > 0 then
                    min_slots, max_slots = math.min(min_slots, size), math.max(max_slots, size)
                end
            end
            include(prototype.module_inventory_size)
            if prototype.quality_affects_module_slots then
                for quality in pairs(prototypes.quality) do
                    if quality ~= "unknown" then include(util.prototype_slots(prototype, quality)) end
                end
            end
            if max_slots > 0 then
                storage.name_to_slot_count[name] = max_slots
                table.insert(storage.module_entities, name)
                storage.max_slot_count = math.max(storage.max_slot_count, max_slots)
                if storage.min_slot_count == 0 or storage.min_slot_count > min_slots then
                    storage.min_slot_count = min_slots
                end
            end
        end
    end
    storage.use_slot_count_target = (storage.min_slot_count ~= storage.max_slot_count)
end

local function remove_invalid_items()
    local removed_entities = {}
    local removed_recipes = {}
    local removed_modules = {}
    local removed_qualities = {}
    -- Possibly could take the first item from the quality prototypes instead of nil?
    local replacement_quality = prototypes.quality["normal"] and "normal" or nil

    --- @param preset PresetConfig
    local function _clean(preset)
        --- @param module_config ModuleConfigSet
        local function _clean_module_config(module_config)
            for _, mc in pairs(module_config.configs) do
                for i = #mc.module_list, 1, -1 do
                    local m = mc.module_list[i]
                    local name = m and m.module and m.module.name
                    ---@diagnostic disable-next-line
                    name = name or m and m.name -- For the older module list format
                    local quality = m and m.module and m.module.quality
                    ---@diagnostic disable-next-line
                    quality = quality or m and m.quality
                    if name and (not prototypes.item[name] or prototypes.item[name].type ~= "module") then
                        removed_modules[name] = true
                        -- Don't shift all subsequent modules into the missing group's slots.
                        mc.module_list[i] = {count = m.count or 1}
                    elseif quality and not prototypes.quality[quality] then
                        removed_qualities[quality] = true
                        local module = m.module or m
                        module.quality = replacement_quality
                    end
                end
            end
        end
        _clean_module_config(preset.default)
        for index = #preset.rows, 1, -1 do
            local row = preset.rows[index]
            local had_entities = #row.target.entities > 0
            local had_recipes = row.target.recipes and #row.target.recipes > 0
            for i = #row.target.entities, 1, -1 do
                local target = row.target.entities[i]
                -- Checks both if an entity was removed, or if its module slots were removed
                if target and not storage.name_to_slot_count[target] then
                    removed_entities[target] = true
                    table.remove(row.target.entities, i)
                end
            end
            if row.target.recipes then
                for i = #row.target.recipes, 1, -1 do
                    local target = row.target.recipes[i]
                    if target and not prototypes.recipe[target.name] then
                        removed_recipes[target.name] = true
                        table.remove(row.target.recipes, i)
                    elseif target and target.quality and not prototypes.quality[target.quality] then
                        -- Normal quality is a wildcard for recipes. Do not silently widen this rule.
                        removed_qualities[target.quality] = true
                        table.remove(row.target.recipes, i)
                    end
                end
            end
            if (had_entities and #row.target.entities == 0) or (had_recipes and #row.target.recipes == 0) then
                table.remove(preset.rows, index)
            else
                _clean_module_config(row.module_configs)
            end
        end
    end
    for _, pdata in pairs(storage._pdata) do
        _clean(pdata.active_config)
        for _, preset in pairs(pdata.saved_presets) do
            if preset ~= pdata.active_config then _clean(preset) end
        end
    end
    for _, work in pairs(storage.delayed_work) do
        _clean(work.preset)
        work.entity_recipe_to_config_cache = {} -- clear the cache
    end
    for k in pairs(removed_entities) do
        log("Module Inserter: Removed Entity " .. k .. " from all configurations")
    end
    for k in pairs(removed_recipes) do
        log("Module Inserter: Removed Recipe " .. k .. " from all configurations")
    end
    for k in pairs(removed_modules) do
        log("Module Inserter: Removed module " .. k .. " from all configurations")
    end
    for k in pairs(removed_qualities) do
        log("Module Inserter: Removed Quality " .. k .. " from all configurations")
    end
end

local function init_global()
    storage.delayed_work = storage.delayed_work or {}
    storage.name_to_slot_count = storage.name_to_slot_count or {}
    storage._pdata = storage._pdata or {}
end

local function init_player(i)
    init_global()
    local pdata = storage._pdata[i] or {}
    local active_config = pdata.active_config or types.make_preset_config("Default Config")
    util.normalize_preset_config(active_config)
    storage._pdata[i] = {
        active_config = active_config,
        saved_presets = pdata.saved_presets or { active_config },
        gui = pdata.gui or {},
        pinned = false,
        cursor = false,
    }
    mi_gui.create(i)
end

local function init_players()
    for i, _ in pairs(game.players) do
        init_player(i)
    end
end

script.on_init(function()
    create_lookup_tables()
    init_global()
    init_players()
end)

script.on_load(function()
    -- Old saves may keep an absolute nth_tick_registered; the queue is authoritative.
    -- Only rebuild local state and subscriptions here, never mutate storage.
    update_on_tick_listener()
end)


local function normalize_all_presets()
    for _, player in pairs(game.players) do
        local pdata = storage._pdata[player.index]
        for _, preset in pairs(pdata.saved_presets) do
            util.normalize_preset_config(preset)
        end
    end
    for _, work in pairs(storage.delayed_work) do
        util.normalize_preset_config(work.preset)
    end
end

script.on_configuration_changed(function()
    target_keys = {}
    next_target = nil
    init_global()
    create_lookup_tables()
    remove_invalid_items()
    normalize_all_presets()
    -- Always remove/rebuild guis
    for pi, pdata in pairs(storage._pdata) do
        local player = game.get_player(pi)
        if player then
            mi_gui.destroy(pdata, player)
            mi_gui.create(pi)
        else
            storage._pdata[pi] = nil
        end
    end
    update_on_tick_listener()
end)

script.on_event("toggle-module-inserter-ex", function(e)
    mi_gui.toggle(make_event_info(e))
end)
script.on_event("get-module-inserter-ex", get_module_inserter)
script.on_event(defines.events.on_lua_shortcut, function(e)
    if e.prototype_name == "miex-get-module-inserter" then
        get_module_inserter(e)
    elseif e.prototype_name == "miex-configure-module-inserter" then
        mi_gui.toggle(make_event_info(e))
    end
end)
script.on_event(defines.events.on_player_selected_area, on_player_selected_area)
script.on_event(defines.events.on_player_alt_selected_area, on_player_alt_selected_area)
script.on_event(defines.events.on_player_reverse_selected_area, on_player_reverse_selected_area)
script.on_event("module-inserter-ex-next-preset", function(e)
    cycle_active_preset(make_event_info(e), true)
end)
script.on_event("module-inserter-ex-previous-preset", function(e)
    cycle_active_preset(make_event_info(e), false)
end)
script.on_event(defines.events.on_runtime_mod_setting_changed, function(e)
    if e.setting == "module-inserter-ex-slots-before-alt-ui" then
        local player = game.get_player(e.player_index)
        if not player then return end
        local pdata = storage._pdata[e.player_index]
        mi_gui.update_module_config_table(player, pdata)
    end
end)

gui.handle_events()

--- @return table<string, fun(e: flib.GuiEventData)>
local function make_handler_table()
    local handler_table = {}
    for group_name, group in pairs(mi_gui.handlers) do
        for name, func in pairs(group) do
            handler_table[group_name .. "_" .. name] = func
        end
    end
    return handler_table
end

gui.add_handlers(make_handler_table(), function(e, handler)
    if not storage._pdata[e.player_index] or (e.element and not e.element.valid) then return end
    handler(make_event_info(e))
end)

script.on_event(defines.events.on_player_created, function(e)
    init_player(e.player_index)
end)

script.on_event(defines.events.on_player_removed, function(e)
    storage._pdata[e.player_index] = nil
    -- Keep the requested work, but never notify a new owner of the same index.
    for _, work in ipairs(storage.delayed_work or {}) do
        if work.player_index == e.player_index then work.player_index = 0 end
    end
end)

remote.add_interface("ModuleInserterEx", {

    --- Opens or closes the configuration window, as the shortcut does (used by GUI Unifyer).
    --- @param player_index int
    toggle_gui = function(player_index)
        if not (game.get_player(player_index) and storage._pdata[player_index]) then return end
        mi_gui.toggle(make_event_info({ player_index = player_index }))
    end,

    --- @param player int|LuaPlayer player index or LuaPlayer to source the config from
    --- @param entity string|LuaEntity Entity name or LuaEntity to get the config for
    --- @return (false|ItemIDAndQualityIDPair)[]? modules nil if no config for the given entity, or an array the same length as modules slots in the config,
    ---         with each index either an ItemIDAndQualityIDPair of the module to place there or false to leave that slot empty
    get_modules_for_entity = function(player, entity)
        if type(player) == "number" then player = game.players[player] end
        if not player or not player.valid then return end

        local ent_name
        local recipe
        if type(entity) == "string" then
            ent_name = entity
        else
            if not entity.valid then return end
            ent_name = util.get_entity_name(entity)
            recipe = util.recipe_pair_from_entity(entity)
        end

        ent_name = util.convert_entity_name(ent_name)

        local pdata = storage._pdata[player.index]
        local module_count = storage.name_to_slot_count[ent_name]
        if not pdata or not module_count then return end
        if type(entity) ~= "string" then
            module_count = util.entity_slots(entity)
            if module_count == 0 then return end
        end
        local module_config = resolve_modules(ent_name, recipe, pdata.active_config, module_count)
        if not module_config or module_config == true then return end

        local result = {}
        local module_at = util.modules_by_slot(module_config)
        for slot = 1, module_count do
            local module = module_at(slot)
            result[slot] = module and { name = module.name, quality = module.quality or "normal" } or false
        end
        return result
    end,

    --- @param player int|LuaPlayer player index or LuaPlayer to source the config from
    --- @param entity_list LuaEntity[] Array of entities to apply modules to
    apply_module_config_to_entities = function(player, entity_list)
        if type(player) == "number" then player = game.players[player] end
        if not player or not player.valid then return end

        local pdata = storage._pdata[player.index]
        if not pdata then return end
        add_work_data(player, pdata.active_config, entity_list)
    end

})
