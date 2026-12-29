require('util')
require('__mferrari_lib__/logic')
require('__mferrari_lib__/enemies') -- CallFrenzyAttack
require('__mferrari_lib__/particles')
local sites = require('sites')
local path = require('construction-path')
local records = require('site-copies')
local retirement = require('stage-retirement')
local helion = require('helion-site')
local display = require('construction-display')
local cost = require('construction-cost')

local completed_event = script.generate_event_name()
local check, sweep
local subscribed = false
local function valid(entity) return entity and entity.valid end
local function watch_sites()
    local list = storage.rsc_silo_under_construction
    local active = list ~= nil and #list > 0
    if active ~= subscribed then
        script.on_nth_tick(60, active and sweep or nil)
        subscribed = active
    end
end

local function add(entity, fields)
    local row = records.add(entity, fields)
    watch_sites()
    return row
end

local function restriction(entity, final)
    if (final and (entity.name == sites.helion.final or storage.st_not_removable_silo))
        or (not final and storage.st_not_removable_site) then
        entity.minable_flag = false
    end
end

local function transfer_protection(entity, unit, keep)
    if keep then entity.destructible = false end
    local re = remote.interfaces.RocketExplosions2
    if unit and re and re.transfer_stage_protection then
        local transferred, permanent = remote.call('RocketExplosions2', 'transfer_stage_protection', unit, entity)
        if transferred and permanent then return true end
    end
    return keep
end

-- Allocate without fast-replace or build events. A missing prototype, rejected
-- allocation or failed retirement must not turn a paid stage into an empty lot.
local function allocate(surface, name, position, force, quality, user, final)
    if not (prototypes.entity[name] and valid(surface) and position and force) then return end
    if quality == false or (quality and not prototypes.quality[quality]) then return end
    local entity = surface.create_entity{name = name, position = position, force = force,
        quality = quality, create_build_effect_smoke = false}
    if not valid(entity) then return end
    restriction(entity, final)
    if valid(user) then entity.last_user = user end
    return entity
end

-- Only the surviving successor is announced, with its permissions, owner and
-- protection already assigned. A subscriber can still consume/refuse it: never
-- recreate the predecessor after a public event that might have refunded it.
local function at_site(entity, surface, point, force)
    if not (valid(entity) and valid(surface) and valid(force)) or entity.surface ~= surface or entity.force ~= force then return false end
    local position = entity.position
    return position.x == point.x and position.y == point.y
end

local function publish(entity, variant, stage, final_building, previous, keep, completed, helion_settings)
    local final = stage == 7
    local surface, point, force = entity.surface, entity.position, entity.force
    keep = transfer_protection(entity, previous, keep)
    if not at_site(entity, surface, point, force) then return end
    local row
    if not final then
        row = add(entity, {busy = true, final_building = final_building, keep_indestructible = keep,
            helion_settings = helion_settings})
    end
    if final and helion_settings then helion.revive(entity, helion_settings)
    else script.raise_script_built{entity = entity} end
    if row then row.busy = nil end
    -- The built listener may consume, move or reassign this exact object.
    -- Do not pave a different world or send a wave against the new owner.
    if not at_site(entity, surface, point, force) or (row and records.record(entity) ~= row) then return end
    if completed then
        path.pave(entity, variant, stage)
        if not at_site(entity, surface, point, force) then return end
        if math.random(0, 1) == 0 then CallFrenzyAttack(surface, entity) end
        if not at_site(entity, surface, point, force) then return end
    end
    local survivor = entity
    if row then survivor = check(row) end
    if completed and at_site(entity, surface, point, force) then script.raise_event(completed_event, {created_entity = entity}) end
    if valid(survivor) then return survivor end
end

local function stalled(row, reason)
    local entity = row.silo
    if not valid(entity) then return end
    if row.entry then entity.disabled_by_script = true end
    reason = reason or 'rsc-status.waiting'
    if row.stalled ~= reason then
        row.stalled = reason
        entity.custom_status = {diode = defines.entity_status_diode.yellow, label = {reason}}
    end
    return entity
end

local function advance(row)
    local old = row.silo
    if not valid(old) or records.on_hold(row) or old.to_be_deconstructed() or old.to_be_upgraded() then return old end
    local variant, current = sites.lookup(old.name)
    if not variant or records.record(old) ~= row then return old end
    -- Both Factorissimo and SE can run other mod code. Reserve the row
    -- before either call, then re-resolve ownership and the site afterwards.
    local surface, force, point = old.surface, old.force, old.position
    row.busy = true
    local indoor = path.indoors(surface)
    local next_stage
    if not indoor and valid(surface) then next_stage = row.entry or path.next_stage(surface, current + 1, variant) end
    row.busy = nil
    if not valid(old) then return end
    if not next_stage or records.record(old) ~= row or records.on_hold(row)
        or old.surface ~= surface or old.force ~= force or old.position.x ~= point.x or old.position.y ~= point.y
        or old.to_be_deconstructed() or old.to_be_upgraded() then return old end
    local final = next_stage == 7
    local final_building = row.final_building or variant.final
    local name = final and final_building or variant.machines[next_stage]
    local unit = old.unit_number
    local keep = row.keep_indestructible and not old.destructible
    -- Outstanding module and removal orders belong to the current machine.
    -- Do not retire it underneath an active robot or a pending move.
    if old.item_request_proxy then return stalled(row, 'rsc-status.requests') end
    if not old.can_be_destroyed() then return stalled(row) end
    row.busy = true
    local entity = allocate(old.surface, name, old.position, old.force, path.quality(old.quality), old.last_user, final)
    local placed = at_site(entity, surface, point, force)
    local wired = placed and (variant ~= sites.helion or helion.link(old, entity))
    if not wired or not retirement.retire(old, variant) then
        if valid(entity) then entity.destroy() end
        row.busy = nil
        return stalled(row, placed and not wired and 'rsc-status.wires' or nil)
    end
    row.busy = nil
    if at_site(entity, surface, point, force) then
        return publish(entity, variant, next_stage, final_building, unit, keep, not row.entry, row.helion_settings)
    end
end

check = function(row)
    local entity = row.silo
    if not valid(entity) or records.on_hold(row) then return entity end
    if row.entry then return advance(row) end
    local finished = entity.products_finished
    local automated = in_list(storage.automated_forces, entity.force.name) ~= nil
    if finished >= row.work_value then
        entity.disabled_by_script = true
        local output = entity.get_output_inventory()
        if automated or not output or output.is_empty() then return advance(row) end
        stalled(row, 'rsc-status.empty-output')
    end
    display.progress(row, automated, finished)
    display.effects(entity, row.stage, automated)
    return entity
end

-- Preserve the existing one-second cadence and backwards visit order. No
-- callbacks mutate list indices. New rows get an immediate check in publish.
sweep = function()
    local list = storage.rsc_silo_under_construction
    records.index()
    local dirty = false
    for i = #list, 1, -1 do
        local row = list[i]
        -- record also rejects invalid entities. Recheck after any callbacks.
        if records.record(row.silo) == row then check(row) end
        if records.record(row.silo) ~= row then dirty = true end
    end
    if dirty then records.compact() end
    watch_sites()
end

-- Stop a finished machine at the first observed completed count. Never add a
-- speculative craft, refund a guessed recipe or retire within the craft event.
local function crafted(event)
    local entity = event.entity
    local row = records.record(entity)
    if not row or row.unpaid or row.transfer or row.busy or row.entry then return end
    if entity.products_finished >= row.work_value then entity.disabled_by_script = true end
end

local seen_recipes, build_filters = {}, {}
for _, variant in ipairs(sites.all) do
    if prototypes.entity[variant.machines[1]] then
        build_filters[#build_filters + 1] = {filter = 'name', name = variant.machines[1]}
    end
    for _, name in ipairs(variant.recipes) do
        if not seen_recipes[name] then
            seen_recipes[name] = true
            local recipe = prototypes.recipe[name]
            local event = recipe and recipe.on_crafted_event
            if event then script.on_event(event, crafted) end
        end
    end
end

-- A pre-existing ghost or an imported blueprint can still name the reactor
-- itself. Later-stage ghosts also represent one kit, never paid work.
if prototypes.entity[sites.helion.machines[1]] then
    script.on_event(defines.events.on_player_setup_blueprint, helion.blueprint)
    for stage = 2, 6 do
        build_filters[#build_filters + 1] = {filter = 'name', name = sites.helion.machines[stage]}
    end
    build_filters[#build_filters + 1] = {filter = 'name', name = sites.helion.final}
end

local function built(event)
    local entity = event.entity
    if not valid(entity) or records.record(entity) then return end
    local variant, stage = sites.lookup(entity.name)
    if entity.name == sites.helion.final then
        -- Script-created hosts (including RSC's own final announcement) are
        -- not placements. Never dismantle an existing host on reannouncement.
        if event.name == defines.events.script_raised_built or helion.publishing(entity) then return end
        local rooms = remote.interfaces['pnuc-external-rooms']
        if event.name == defines.events.script_raised_revive and rooms and rooms.registered_helion
            and remote.call('pnuc-external-rooms', 'registered_helion', entity) then return end
        if not valid(entity) then return end
        variant = sites.helion
    end
    if not variant or (stage ~= 1 and variant ~= sites.helion) then return end
    local surface = entity.surface
    if path.indoors(surface) or not valid(entity) or entity.surface ~= surface then return end
    local first = path.next_stage(surface, 1, variant)
    if not valid(entity) or entity.surface ~= surface or records.record(entity) then return end
    local user = event.player_index and game.get_player(event.player_index)
    if user then entity.last_user = user end
    local targets = variant == sites.helion and helion.settings(event.tags) or nil
    if stage ~= 1 then
        local site = allocate(surface, variant.machines[first], entity.position, entity.force,
            path.quality(entity.quality), entity.last_user, false)
        if site and (not at_site(site, surface, entity.position, entity.force) or not helion.link(entity, site)) then
            site.destroy(); site = nil
        end
        if not retirement.undo_placement(entity, variant, not site) then
            if site then site.destroy() end
        elseif valid(site) then
            publish(site, variant, first, variant.final, nil, nil, false, targets)
        end
        return
    end
    local row = add(entity, {final_building = variant.final, helion_settings = targets})
    restriction(entity, false)
    if first ~= 1 or path.quality(entity.quality) ~= entity.quality.name then row.entry = first end
    check(row)
end

for _, event in ipairs({defines.events.on_built_entity, defines.events.on_robot_built_entity,
    defines.events.script_raised_built, defines.events.script_raised_revive, defines.events.on_space_platform_built_entity}) do
    script.on_event(event, built, build_filters)
end
script.on_event(defines.events.on_entity_cloned, function(event)
    local dest = event.destination
    if not valid(dest) or not sites.lookup(dest.name) then return end
    records.cloned(event)
    watch_sites()
end)
script.on_event(defines.events.on_runtime_mod_setting_changed, display.settings)
script.on_event(defines.events.on_forces_merging, records.merging)

local function setup()
    storage.rsc_silo_under_construction = storage.rsc_silo_under_construction or {}
    storage.automated_forces = storage.automated_forces or {}
    storage.skip_construction_stage = storage.skip_construction_stage or {}
    local startup = settings.startup
    storage.st_insert_material_work = startup['rsc-st-work-for-insert-material'].value
    storage.st_remove_stone_work = startup['rsc-st-work-for-remove-stone'].value
    storage.st_not_removable_silo = startup['rsc-st-not-removable-silo'].value
    storage.st_not_removable_site = startup['rsc-st-not-removable-site'].value
    storage.st_dont_place_tiles = startup['rsc-st-dont-place-tiles'].value
    storage.st_enable_se_cargo = prototypes.recipe[sites.cargo.recipe] ~= nil
    storage.st_enable_se_probe = prototypes.recipe[sites.probe.recipe] ~= nil
    storage.rsc_site_by_unit = nil
    records.compact()
    display.settings()
    for _, force in pairs(game.forces) do
        for _, variant in ipairs(sites.all) do
            local tech = force.technologies[variant.technology]
            -- A project retaining its own recipe ID has no unlock to swap.
            if tech and tech.researched and variant.recipe ~= variant.final then
                local kit, original = force.recipes[variant.recipe], force.recipes[variant.final]
                local redirected = false
                for _, effect in ipairs(tech.prototype.effects) do
                    if effect.type == 'unlock-recipe' and effect.recipe == variant.recipe then redirected = true; break end
                end
                if kit and redirected then
                    kit.enabled = true
                    if original then original.enabled = false end
                elseif variant.setting and startup[variant.setting] and not startup[variant.setting].value and original then
                    original.enabled = true
                end
            end
        end
    end
    watch_sites()
end
script.on_init(setup)
script.on_configuration_changed(setup)
script.on_load(watch_sites)

local interface = {open_helion_site = cost.open_helion_site}
function interface.prepare_site_move(source, destination)
    if not valid(source) or not valid(destination) or path.indoors(destination.surface) then return false end
    return records.prepare(source, destination)
end
interface.cancel_site_move = records.cancel
function interface.finish_site_move(destination)
    if not valid(destination) or path.indoors(destination.surface) then return false end
    return records.finish(destination)
end
function interface.restart_site_copy(destination)
    if not valid(destination) or path.indoors(destination.surface) then return 'not-available' end
    return records.restart(destination)
end
commands.add_command('rsc-recover', {'rsc-status.recover-help'}, retirement.recover)
commands.add_command('rsc-restart-copy', {'rsc-copy.help'}, function(event)
    local player = event.player_index and game.get_player(event.player_index)
    if not player then return end
    local dest, result = player.selected, 'not-available'
    local group = player.permission_group or game.permissions.get_group(0)
    if player.controller_type == defines.controllers.spectator or not group
        or not group.allows_action(defines.input_action.deconstruct) or not group.allows_action(defines.input_action.build) then
        result = 'permission'
    elseif valid(dest) and dest.force == player.force and player.can_reach_entity(dest) then
        result = interface.restart_site_copy(dest)
    end
    player.print({'rsc-copy.' .. result})
end)

-- Explicit scenario upgrades bypass work/output gates, not copy, move or indoor
-- guards. Use the actual rows, with a fixed upper bound, not a deep-copied ledger.
local bulk_active = false
local function bulk(force)
    if bulk_active then return end
    bulk_active = true
    local list = storage.rsc_silo_under_construction
    for i = 1, #list do
        local row = list[i]
        if valid(row.silo) and (not force or row.silo.force == force) then advance(row) end
    end
    bulk_active = false
end
function interface.UpgradeConstruction() bulk() end
function interface.UpgradeForceConstruction(force_name)
    local force = force_name and game.forces[force_name]
    if force then bulk(force) end
end
function interface.add_automated_force(force_name)
    if type(force_name) == 'string' then add_list(storage.automated_forces, force_name) end
end
function interface.add_skip_construction_stage(stage)
    if type(stage) == 'number' and stage >= 1 and stage < 6 and stage % 1 == 0 then
        add_list(storage.skip_construction_stage, stage)
    end
end
function interface.get_on_silo_stage_finished() return completed_event end

-- Public creation on a vacant site. Preserve custom final buildings and the
-- legacy protection_predecessor contract for producers that already retired one.
function interface.create_site(args)
    if type(args) ~= 'table' then return end
    local stage, surface = args.stage, args.surface
    if type(stage) ~= 'number' or stage < 2 or stage > 6 or stage % 1 ~= 0 then return end
    if not valid(surface) or path.indoors(surface) then return end
    local final = args.final_building or sites.main.final
    if not prototypes.entity[final] or sites.lookup(final) then return end
    local variant = sites.for_final(final)
    local entity = allocate(surface, variant.machines[stage], args.position, args.force, path.quality(args.quality), args.last_user, false)
    if entity then return publish(entity, variant, stage, final, args.protection_predecessor, args.keep_indestructible, false) end
end

-- RocketExplosions2 keeps custody of the modules. Reserve stage four before
-- retiring the silo. A nil return with a still-valid silo is a refusal, not a
-- reason for either caller to invent a second copy of the building or modules.
function interface.replace_failed_silo(silo, keep)
    if not valid(silo) or silo.type ~= 'rocket-silo' then return end
    local surface, force, pos = silo.surface, silo.force, silo.position
    if path.indoors(surface) or not valid(silo) or silo.surface ~= surface or silo.force ~= force
        or silo.position.x ~= pos.x or silo.position.y ~= pos.y or not silo.can_be_destroyed()
        or silo.item_request_proxy or silo.to_be_deconstructed() or silo.to_be_upgraded() then return end
    -- The failure handler owns the module escrow. If a listener has put
    -- anything back in the silo, the original must remain the owner.
    local modules = silo.get_module_inventory()
    if modules and not modules.is_empty() then return end
    local name, unit = silo.name, silo.unit_number
    local variant = sites.for_final(name)
    local entity = allocate(silo.surface, variant.machines[4], silo.position, silo.force, path.quality(silo.quality), silo.last_user, false)
    if not entity then return end
    if not silo.destroy{raise_destroy = true} then
        if valid(entity) then entity.destroy() end
        return
    end
    if at_site(entity, surface, pos, force) and entity.name == variant.machines[4] then
        return publish(entity, variant, 4, name, unit, keep, false)
    end
end

remote.add_interface('RocketSiloCon', interface)
