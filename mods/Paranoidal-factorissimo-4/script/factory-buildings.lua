local get_factory_by_building = remote_api.get_factory_by_building
local find_surrounding_factory = remote_api.find_surrounding_factory
local same_settings = require("util").table.compare
local Passages = require("script.passages")
local Adjacent = require("script.connections.adjacent")

local has_layout = has_layout
local floor, ceil = math.floor, math.ceil

local is_inside_sandbox, destroy_factory_with_interior -- defined below

-- Active mods cannot change during a session.
local skip_factory_surface_check = script.active_mods["warptorio-space-age"] or script.active_mods["Warp-Drive-Machine"] or script.active_mods["warptorio2"]
local space_exploration_active = script.active_mods["space-exploration"] ~= nil

local building_filters = factorissimo.entity_filters {BUILDING_TYPE}

-- Paranoidal: factories are immune to quality and defects. The quality of the building does not change
-- its ports or the quality of its internal entities (fluid ports, power pole, indicators, roboport).
-- Existing interiors keep their saved layout; moving one does not delete legacy ports.
local function factory_quality()
    return prototypes.quality.normal
end

-- INITIALIZATION --

-- Derived index, not saved. The two quarter-rate jobs visit only their quarter instead of scanning all IDs.
local factory_groups = {{}, {}, {}, {}}
local custom_upgrades, free_positions, aliases = {}, {}, {}
-- Old saves can contain several keys for one table, even without its original key.
-- Keep a single fallback for derived work; never rekey the save during load.
local fallback_keys = {}
local function work_key(factory)
    return fallback_keys[factory] or factory.id
end

-- Compared only within one statistics pass, never saved or compared across peers.
local placement_revision = 0
function factorissimo.factory_placement_revision()
    return placement_revision
end
function factorissimo.invalidate_factory_placement()
    placement_revision = placement_revision + 1
end
local function floor_slot(factory)
    if factory.inside_x and factory.inside_y then return 1 + (factory.inside_x + 8 * factory.inside_y) / 512 end
end
function factorissimo.factory_group(group)
    return factory_groups[group + 1]
end
local function index_factory_groups()
    factory_groups = {{}, {}, {}, {}}
    custom_upgrades, free_positions, aliases, fallback_keys = {}, {}, {}, {}
    placement_revision = placement_revision + 1
    for id, factory in pairs(storage.factories or {}) do
        if id ~= factory.id then
            aliases[factory] = true
            if storage.factories[factory.id] ~= factory and not fallback_keys[factory] then
                fallback_keys[factory] = id
            end
        end
        if id == work_key(factory) then
            factory_groups[id % 4 + 1][id] = factory
            if factory.layout and factory.layout.upgrades then custom_upgrades[id] = factory end
        end
    end
    for id, factory in pairs(storage.saved_factories or {}) do
        if id ~= factory.id then aliases[factory] = true end
    end
    for unit, factory in pairs(storage.factories_by_entity or {}) do
        local hull = factory.building
        if not (hull and hull.valid and hull.unit_number == unit) then aliases[factory] = true end
    end
    for index, list in pairs(storage.surface_factories or {}) do
        for key, factory in pairs(list) do
            if key ~= floor_slot(factory) or not (factory.inside_surface and factory.inside_surface.valid
                and factory.inside_surface.index == index) then aliases[factory] = true end
        end
    end
    factorissimo.index_roboport_factories()
end
factorissimo.index_factory_groups = index_factory_groups
factorissimo.on_event(factorissimo.events.on_load(), index_factory_groups)

local function highest_factory_id()
    local highest = storage.last_factory_id or 0
    for id in pairs(storage.factories) do
        if id > highest then highest = id end
    end
    for id in pairs(storage.was_deleted) do
        if id > highest then highest = id end
    end
    return highest
end

local function copy_source(ghost, tags)
    local source = tags and tags.id and storage.factories[tags.id]
    if source and source.built and source.force == ghost.force then return source end
end

-- Ghost overlays have no saved IDs: the engine removes them with the ghost,
-- or earlier if a sprite prototype disappears. Find the targets, not just
-- the surviving sprites. Never clear another factory's indicators or ports.
local function refresh_copy_ghosts()
    local targets = {}
    for _, surface in pairs(game.surfaces) do
        for _, ghost in pairs(surface.find_entities_filtered{type = "entity-ghost", ghost_type = BUILDING_TYPE}) do
            if has_layout(ghost.ghost_name) then
                local source = copy_source(ghost, ghost.tags)
                -- ghost_unit_number belongs to the destroyed building and is nil for blueprint copies.
                if source then targets[ghost.unit_number] = {ghost = ghost, source = source} end
            end
        end
    end
    if not next(targets) then return end
    for _, object in pairs(rendering.get_all_objects(script.mod_name)) do
        if object.type == "sprite" and object.only_in_alt_mode and object.render_layer == "entity-info-icon" then
            local entity = object.target.entity
            if entity and entity.valid and entity.type == "entity-ghost" and targets[entity.unit_number] then
                object.destroy()
            end
        end
    end
    for _, entry in pairs(targets) do factorissimo.update_overlay(entry.source, entry.ghost) end
end

factorissimo.on_event(factorissimo.events.on_init(), function(changes)
    storage.last_floor_reset = nil
    -- List of all factories
    storage.factories = storage.factories or {}
    -- Map: Id from item-with-tags -> Factory
    storage.saved_factories = storage.saved_factories or {}
    -- Map: Entity unit number -> Factory it is a part of
    storage.factories_by_entity = storage.factories_by_entity or {}
    -- Map: Surface index -> list of factories on it
    storage.surface_factories = storage.surface_factories or {}
    -- Ids of deleted factories. https://github.com/notnotmelon/factorissimo-2-notnotmelon/issues/211
    storage.was_deleted = storage.was_deleted or {}
    -- Factory ids are never reused: blueprints and stale items may still carry the id of a deleted factory.
    storage.last_factory_id = highest_factory_id()
    index_factory_groups()

    -- Live buildings are registered so that their binding is dropped in on_object_destroyed;
    -- bindings of buildings that no longer exist are removed here.
    local refresh_art = changes and (script.active_mods["Paranoidal-PixelArt"] or changes.mod_changes["Paranoidal-PixelArt"])
    local by_entity = storage.factories_by_entity
    for unit_number, factory in pairs(by_entity) do
        local building = factory.building
        if not (factory.built and building and building.valid and building.unit_number == unit_number) then
            by_entity[unit_number] = nil
        end
    end
    for _, factory in pairs(storage.factories) do
        local building = factory.building
        if factory.built and building and building.valid then
            by_entity[building.unit_number] = factory
            script.register_on_object_destroyed(building)
            if refresh_art and (factory.inside_overlay_controller or factory.outside_overlay_displays) then
                factorissimo.update_overlay(factory, nil, true)
            end
        end
    end
    if refresh_art and next(by_entity) then refresh_copy_ghosts() end
end)

-- RECURSION TECHNOLOGY --

local function was_this_placed_on_a_space_exploration_spaceship(layout, building)
    if not space_exploration_active then
        return false
    end

    if layout.surface_override ~= "space-factory-floor" then
        return false
    end

    local surface = building.surface
    if surface.name == "se-spaceship-factory-floor" then -- recursion
        return true
    end

    local x, y = building.position.x, building.position.y
    local D = layout.outside_size / 2
    local area = {{x - D, y - D}, {x + D, y + D}}
    return 1 == surface.count_tiles_filtered {
        area = area,
        name = "se-spaceship-floor",
        limit = 1,
    }
end

local function surface_localised_name(surface)
    if surface.localised_name then
        return surface.localised_name
    elseif surface.planet and surface.planet.prototype.localised_name then
        return {"", "[img=space-location.", surface.planet.name, "] ", surface.planet.prototype.localised_name}
    else
        return {"?", {"space-location-name." .. surface.name}, surface.name}
    end
end

--- @return string
local function which_surface_should_this_new_factory_be_placed_on(layout, building)
    if was_this_placed_on_a_space_exploration_spaceship(layout, building) then
        return "se-spaceship-factory-floor"
    end

    local surface = building.surface
    if layout.surface_override then
        return layout.surface_override
    elseif surface.platform then
        return "space-factory-floor"
    elseif surface.planet then
        return surface.planet.name:gsub("%-factory%-floor", "") .. "-factory-floor"
    else
        return surface.name:gsub("%-factory%-floor", "") .. "-factory-floor"
    end
end

local function is_legacy_factory_floor(surface_name)
    return surface_name:match("^%d+%-factory%-floor$") ~= nil
end

--- Returns a message when the factory cannot work at the place of its building, nil otherwise.
local function placement_problem(factory, building)
    local surface = building.surface
    local inside_surface = factory.inside_surface

    -- Check if a player is trying to cheat by moving factories between surfaces.
    if not skip_factory_surface_check and inside_surface and inside_surface.valid then
        -- https://github.com/notnotmelon/factorissimo-2-notnotmelon/issues/268
        local surface_name = inside_surface.name:gsub("%-factory%-floor%-factory%-floor", "-factory-floor")
        if surface_name ~= which_surface_should_this_new_factory_be_placed_on(factory.layout, building) and not is_legacy_factory_floor(surface_name) then
            return {"factory-connection-text.invalid-placement-surface", surface_localised_name(inside_surface), surface_localised_name(surface)}
        end
    end

    if settings.global["Factorissimo2-free-recursion"].value then
        return nil
    end

    local surrounding_factory = find_surrounding_factory(surface, building.position)
    if not surrounding_factory or not surrounding_factory.layout then
        return nil
    end

    local force = surrounding_factory.force
    if not (force and force.valid) then force = building.force end
    local technologies = force.technologies
    local has_tech_t2 = technologies["factory-recursion-t2"].researched
    local has_tech_t1 = has_tech_t2 or technologies["factory-recursion-t1"].researched

    local inner_tier = factory.layout.tier or 0
    local outer_tier = surrounding_factory.layout.tier or 0
    if not has_tech_t2 and inner_tier >= outer_tier then
        return {"factory-connection-text.invalid-placement-recursion-2"}
    end

    if not has_tech_t1 then -- cannot do any recursion
        return {"factory-connection-text.invalid-placement-recursion-1"}
    end

    return nil
end

--- Updates factory.inactive. Returns true when an inactive factory became active again.
--- Inactive factories lose ports, passages and their external power link, not local generation.
--- Warn when the factory becomes inactive or when it has just been placed.
local function set_factory_active_or_inactive(factory, announce)
    local was_inactive = factory.inactive
    local building = factory.building
    if not building or not building.valid then
        factory.inactive = false
        factorissimo.clear_factory_specialization(factory)
        return false
    end

    local msg = placement_problem(factory, building)
    factory.inactive = msg ~= nil
    factorissimo.sync_factory_specialization(factory)
    if not msg then return was_inactive == true end

    -- TODO: vanilla bug; `player.mine_entity` does not respect event.buffer
    if announce or not was_inactive then
        factorissimo.create_flying_text {position = building.position, text = msg}
    end

    factorissimo.stop_factory_requests(factory)
    factorissimo.disconnect_factory_connections(factory)
    Passages.remove(factory)
    factorissimo.disconnect_exterior_power(factory)
    return false
end

local DEFAULT_FACTORY_UPGRADES = {
    {"factorissimo", "build_lights_upgrade"},
    {"factorissimo", "build_greenhouse_upgrade"},
    {"factorissimo", "build_display_upgrade"},
    {"factorissimo", "build_roboport_upgrade"}
}

-- A saved layout can outlive its provider. Keep the list and retry on the next
-- normal upgrade pass. A present callback may have side effects: never replay or mask its errors.
local missing_upgrades = {}
local function run_custom_upgrade(factory, mod, method)
    local interface = remote.interfaces[mod]
    if interface and interface[method] then
        remote.call(mod, method, factory)
        return
    end
    local key = mod .. "\0" .. method
    if not missing_upgrades[key] then
        missing_upgrades[key] = true
        log("Factorissimo: unavailable layout upgrade " .. mod .. "." .. method .. " for factory #" .. tostring(factory.id))
    end
end

--- Runs the upgrade functions of a factory. `custom_only` limits this to factories whose layout
--- (added by another mod) defines its own upgrades.
local function build_factory_upgrades(factory, custom_only)
    local layout = factory.layout
    if not layout then return end
    local upgrades = layout.upgrades
    if custom_only and not upgrades then return end
    for _, upgrade in pairs(upgrades or DEFAULT_FACTORY_UPGRADES) do
        assert(#upgrade == 2)
        local mod, upgrade_function = upgrade[1], upgrade[2]
        if mod == "factorissimo" then
            factorissimo[upgrade_function](factory)
        else
            run_custom_upgrade(factory, mod, upgrade_function)
        end
    end
end

--- If a factory factory is built without proper recursion technology, it will be inactive.
--- This function reactivates these factories once the research is complete.
--- With `recheck`, reactivated factories immediately restore their connections.
local function activate_factories(recheck)
    for id, factory in pairs(storage.factories) do
        if id ~= work_key(factory) then goto continue end
        local reactivated = set_factory_active_or_inactive(factory)
        if reactivated and factory.built then
            factorissimo.update_power_connection(factory)
            if recheck then
                factorissimo.recheck_factory_connections(factory)
                Passages.add(factory)
            end
        end
        build_factory_upgrades(factory)
        ::continue::
    end
end
-- Connections of all built factories are rechecked by connections.lua in the same on_init/on_configuration_changed.
factorissimo.on_event(factorissimo.events.on_init(), function()
    factorissimo.prepare_floor_lighting()
    activate_factories(false)
    storage.greenhouse_base_solar_ready = true
end)


local RECURSION_TECHNOLOGIES = {
    ["factory-recursion-t1"] = true,
    ["factory-recursion-t2"] = true,
}
local UPGRADE_TECHNOLOGIES = {
    ["factory-interior-upgrade-lights"] = true,
    ["factory-upgrade-greenhouse"] = true,
    ["factory-interior-upgrade-display"] = true,
    ["factory-interior-upgrade-roboport"] = true,
}

factorissimo.on_event({defines.events.on_research_finished, defines.events.on_research_reversed}, function(event)
    if not storage.factories then return end -- In case any mod or scenario script calls LuaForce.research_all_technologies() during its on_init
    local research = event.research
    local name = research.name
    if RECURSION_TECHNOLOGIES[name] then
        activate_factories(true)
    elseif UPGRADE_TECHNOLOGIES[name] then
        local force_index = research.force.index
        for id, factory in pairs(storage.factories) do
            local force = factory.force
            if id == work_key(factory) and force and force.valid and force.index == force_index then
                build_factory_upgrades(factory)
            end
        end
    else
        -- Upgrades added by other mods through custom layouts may depend on any technology.
        for _, factory in pairs(custom_upgrades) do build_factory_upgrades(factory, true) end
    end
end)

local function update_recursion_techs(force)
    if settings.global["Factorissimo2-hide-recursion"] and settings.global["Factorissimo2-hide-recursion"].value then
        force.technologies["factory-recursion-t1"].enabled = false
        force.technologies["factory-recursion-t2"].enabled = false
    elseif settings.global["Factorissimo2-hide-recursion-2"] and settings.global["Factorissimo2-hide-recursion-2"].value then
        force.technologies["factory-recursion-t1"].enabled = true
        force.technologies["factory-recursion-t2"].enabled = false
    else
        force.technologies["factory-recursion-t1"].enabled = true
        force.technologies["factory-recursion-t2"].enabled = true
    end
end

factorissimo.on_event(defines.events.on_force_reset, function(event)
    if not storage.factories then return end
    update_recursion_techs(event.force)
    -- Recursion is governed by the parent, which can belong to another force.
    activate_factories(true)
    factorissimo.dispatch_changed()
end)

local RECURSION_SETTINGS = {
    ["Factorissimo2-free-recursion"] = true,
    ["Factorissimo2-hide-recursion"] = true,
    ["Factorissimo2-hide-recursion-2"] = true,
}

factorissimo.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
    if not RECURSION_SETTINGS[event.setting] then return end
    if not storage.factories then return end

    activate_factories(true)
    for _, force in pairs(game.forces) do
        update_recursion_techs(force)
    end
end)

factorissimo.on_event(defines.events.on_force_created, function(event)
    local force = event.force
    update_recursion_techs(force)
end)

factorissimo.on_event(factorissimo.events.on_init(), function()
    for _, force in pairs(game.forces) do
        update_recursion_techs(force)
    end
end)

-- FACTORY GENERATION --

factorissimo.on_event(defines.events.on_surface_created, function(event)
    local surface = game.get_surface(event.surface_index)
    if not surface.name:find("%-factory%-floor$") then return end

    local mgs = surface.map_gen_settings
    mgs.width = 2
    mgs.height = 2
    surface.map_gen_settings = mgs
end)

--- searches a factory floor for "holes" where a new factory could be created
--- else returns the next position
local function find_first_unused_position(surface)
    local factories = storage.surface_factories[surface.index]
    if not factories then return 1 end
    local index = free_positions[surface.index] or 1
    while factories[index] do index = index + 1 end
    free_positions[surface.index] = index
    return index
end

local function surface_sanity_checks(surface)
    if remote.interfaces["RSO"] then -- RSO compatibility
        pcall(remote.call, "RSO", "ignoreSurface", surface.name)
    end

    if surface.name == "space-factory-floor" then
        surface.localised_name = {"space-location-name.space-factory-floor"}
        surface.set_property("gravity", 0)
        surface.set_property("pressure", 0)
        surface.set_property("magnetic-field", 0)
    elseif surface.name == "se-spaceship-factory-floor" then
        surface.localised_name = {"space-location-name.se-spaceship-factory-floor"}
        surface.set_property("gravity", 0)
        surface.set_property("pressure", 0)
        surface.set_property("magnetic-field", 0)
    else
        surface.localised_name = surface_localised_name(surface)
    end

    -- Reapplying even identical settings is costly. Remember only
    -- the last floor, in storage so a joining peer makes the same decision. Compare
    -- the full readback after the hooks: a 2x2 floor can still have altered settings.
    local last = storage.last_floor_reset
    if last and last.surface == surface and same_settings(last.settings, surface.map_gen_settings) then return end
    surface.map_gen_settings = {width = 2, height = 2}
    storage.last_floor_reset = {surface = surface, settings = surface.map_gen_settings}
end

local function create_factory_surface(surface_name)
    assert(_G.surface == nil)

    if remote.interfaces["RSO"] then -- RSO compatibility
        pcall(remote.call, "RSO", "ignoreSurface", surface_name)
    end

    local surface = game.get_surface(surface_name)
    if surface then
        return surface
    end

    local planet = game.planets[surface_name]
    if planet then
        return planet.create_surface()
    end

    return game.create_surface(surface_name, {width = 2, height = 2})
end

local function next_factory_id()
    storage.was_deleted = storage.was_deleted or {}
    local id = (storage.last_factory_id or 0) + 1
    while storage.factories[id] or storage.was_deleted[id] do id = id + 1 end
    storage.last_factory_id = id
    return id
end

local function create_factory_position(layout, building)
    local surface_name = which_surface_should_this_new_factory_be_placed_on(layout, building)
    local surface = game.get_surface(surface_name)

    if not surface then
        surface = create_factory_surface(surface_name)
    end
    if not storage.surface_factories[surface.index] then
        surface.daytime = 0.5
        surface.freeze_daytime = true
    end

    surface_sanity_checks(surface)

    local n = find_first_unused_position(surface) - 1
    local FACTORISSIMO_CHUNK_SPACING = 16
    local cx = FACTORISSIMO_CHUNK_SPACING * (n % 8)
    local cy = FACTORISSIMO_CHUNK_SPACING * floor(n / 8)
    -- To make void chnks show up on the map, you need to tell them they've finished generating.
    for xx = -2, 2 do
        for yy = -2, 2 do
            surface.set_chunk_generated_status({cx + xx, cy + yy}, defines.chunk_generated_status.entities)
        end
    end
    surface.destroy_decoratives {area = {{32 * (cx - 2), 32 * (cy - 2)}, {32 * (cx + 2), 32 * (cy + 2)}}}
    factorissimo.spawn_maraxsis_water_shaders(surface, {x = cx, y = cy})

    local factory = {}
    factory.inside_surface = surface
    factory.inside_x = 32 * cx
    factory.inside_y = 32 * cy
    factory.stored_pollution = 0
    factory.outside_x = building.position.x
    factory.outside_y = building.position.y
    factory.outside_door_x = factory.outside_x + layout.outside_door_x
    factory.outside_door_y = factory.outside_y + layout.outside_door_y
    factory.outside_surface = building.surface

    storage.surface_factories[surface.index] = storage.surface_factories[surface.index] or {}
    storage.surface_factories[surface.index][n + 1] = factory

    factory.id = next_factory_id()
    storage.factories[factory.id] = factory
    factory_groups[factory.id % 4 + 1][factory.id] = factory

    return factory
end

local SE_SPACESHIP_TILE_MAPPING = {
    ["space-factory-floor"] = "se-spaceship-factory-floor",
    ["space-factory-entrance"] = "se-spaceship-factory-entrance",
}
local NO_TILE_MAPPING = {}

local function get_tile_name_mapping(surface)
    if surface.name == "se-spaceship-factory-floor" then return SE_SPACESHIP_TILE_MAPPING end
    return NO_TILE_MAPPING
end

--- Bounds of all tiles a layout places, relative to the factory center.
local function layout_tile_bounds(layout)
    local xmin, ymin, xmax, ymax = 0, 0, 0, 0
    local function include(x1, y1, x2, y2)
        if x1 < xmin then xmin = x1 end
        if y1 < ymin then ymin = y1 end
        if x2 > xmax then xmax = x2 end
        if y2 > ymax then ymax = y2 end
    end
    for _, rect in pairs(layout.rectangles) do include(rect.x1, rect.y1, rect.x2, rect.y2) end
    for _, mosaic in pairs(layout.mosaics or {}) do include(mosaic.x1, mosaic.y1, mosaic.x2, mosaic.y2) end
    for _, cpos in pairs(layout.connections) do include(floor(cpos.inside_x), floor(cpos.inside_y), ceil(cpos.inside_x) + 1, ceil(cpos.inside_y) + 1) end
    return floor(xmin), floor(ymin), ceil(xmax), ceil(ymax)
end

local function add_tile_rect(tiles, tile_name, xmin, ymin, xmax, ymax) -- tiles is rw
    local i = #tiles
    for x = xmin, xmax - 1 do
        for y = ymin, ymax - 1 do
            i = i + 1
            tiles[i] = {name = tile_name, position = {x, y}}
        end
    end
end

-- Water under every tile of the factory. Tiles outside the layout stay out-of-map forever,
-- so their hidden tile is never visible and is not set.
local function add_hidden_tile_rect(factory)
    local surface = factory.inside_surface
    local xmin, ymin, xmax, ymax = layout_tile_bounds(factory.layout)
    xmin, ymin = factory.inside_x + xmin, factory.inside_y + ymin
    xmax, ymax = factory.inside_x + xmax, factory.inside_y + ymax

    local position = {0, 0}
    local set_hidden_tile = surface.set_hidden_tile
    for x = xmin, xmax - 1 do
        position[1] = x
        for y = ymin, ymax - 1 do
            position[2] = y
            set_hidden_tile(position, "water")
        end
    end
end

local function add_tile_mosaic(tiles, tile_name, xmin, ymin, xmax, ymax, pattern) -- tiles is rw
    local i = #tiles
    for x = 0, xmax - xmin - 1 do
        for y = 0, ymax - ymin - 1 do
            if (string.sub(pattern[y + 1], x + 1, x + 1) == "+") then
                i = i + 1
                tiles[i] = {name = tile_name, position = {x + xmin, y + ymin}}
            end
        end
    end
end

-- A refused helper must not discard the paid hull or an existing interior. Keep
-- successful components and retry only missing ones, with a bounded backoff.
function factorissimo.retry_infrastructure(factory)
    if not factory.id or factory.repair_scheduled then return end
    factory.repair_scheduled = true
    factory.repair_delay = math.min((factory.repair_delay or 15) * 2, 3600)
    factorissimo.execute_later("factory_retry_infrastructure", factory.repair_delay, factory.id)
end

local function ensure_interior(factory)
    factorissimo.get_or_create_inside_power_pole(factory)
    if factory.radar and factory.radar.valid then
        if factory.radar.force ~= factory.force then factory.radar.force = factory.force end
        return
    end
    local radar = factory.inside_surface.create_entity {
        name = factory.layout.hidden_radar or "factory-hidden-radar",
        position = {factory.inside_x, factory.inside_y}, force = factory.force,
    }
    if not radar then factorissimo.retry_infrastructure(factory); return end
    radar.destructible = false
    factory.radar = radar
end

local function ensure_exterior(factory)
    local surface, layout = factory.outside_surface, factory.layout
    local function ensure(key, name)
        if factory[key] and factory[key].valid then
            if factory[key].force ~= factory.force then factory[key].force = factory.force end
            return
        end
        local entity = surface.create_entity {name = name, position = {factory.outside_x, factory.outside_y}, force = factory.force}
        if not entity then factorissimo.retry_infrastructure(factory); return end
        entity.destructible, entity.operable, entity.rotatable = false, false, false
        factory[key] = entity
    end
    ensure("outside_energy_receiver", layout.outside_energy_receiver_type)
    if surface.has_global_electric_network then ensure("global_electric_network_pole", "factory-global-electric-network-pole") end
end

factorissimo.register_delayed_function("factory_retry_infrastructure", function(id)
    local factory = storage.factories[id]
    if not (factory and factory.repair_scheduled) then return end
    factory.repair_scheduled = nil
    if not (factory.layout and not factory.removing and factory.force and factory.force.valid
        and factory.inside_surface and factory.inside_surface.valid) then return end
    local hull = factory.building
    if factory.built and not (hull and hull.valid and hull.force == factory.force and hull.surface == factory.outside_surface
        and hull.position.x == factory.outside_x and hull.position.y == factory.outside_y) then return end
    ensure_interior(factory)
    if factory.built then
        ensure_exterior(factory)
        factorissimo.update_power_connection(factory)
    end
    -- Replay only the two idempotent native builders that can report missing components.
    for _, upgrade in pairs(factory.layout.upgrades or DEFAULT_FACTORY_UPGRADES) do
        if upgrade[1] == "factorissimo" then
            if upgrade[2] == "build_roboport_upgrade" then factorissimo.build_roboport_upgrade(factory)
            elseif upgrade[2] == "build_display_upgrade" and not (factory.inside_overlay_controller and factory.inside_overlay_controller.valid) then
                factorissimo.build_display_upgrade(factory)
                if factory.built then factorissimo.update_overlay(factory) end
            end
        end
    end
    if not factory.repair_scheduled then factory.repair_delay = nil end
end)

local function create_factory_interior(layout, building)
    local force = building.force

    local factory = create_factory_position(layout, building)
    factory.building = building
    factory.layout = layout
    if layout.upgrades then custom_upgrades[factory.id] = factory end
    factory.force = force
    factory.quality = factory_quality()
    factory.inside_door_x = layout.inside_door_x + factory.inside_x
    factory.inside_door_y = layout.inside_door_y + factory.inside_y

    local tile_name_mapping = get_tile_name_mapping(factory.inside_surface)

    local tiles = {}
    for _, rect in pairs(layout.rectangles) do
        local tile_name = tile_name_mapping[rect.tile] or rect.tile
        add_tile_rect(tiles, tile_name, rect.x1 + factory.inside_x, rect.y1 + factory.inside_y, rect.x2 + factory.inside_x, rect.y2 + factory.inside_y)
    end
    for _, mosaic in pairs(layout.mosaics or {}) do
        local tile_name = tile_name_mapping[mosaic.tile] or mosaic.tile
        add_tile_mosaic(tiles, tile_name, mosaic.x1 + factory.inside_x, mosaic.y1 + factory.inside_y, mosaic.x2 + factory.inside_x, mosaic.y2 + factory.inside_y, mosaic.pattern)
    end
    for _, cpos in pairs(layout.connections) do
        local tile_name = tile_name_mapping[layout.connection_tile] or layout.connection_tile
        table.insert(tiles, {name = tile_name, position = {factory.inside_x + cpos.inside_x, factory.inside_y + cpos.inside_y}})
    end
    factory.inside_surface.set_tiles(tiles)
    add_hidden_tile_rect(factory)

    ensure_interior(factory)
    factorissimo.spawn_cerys_entities(factory)
    factory.inside_overlay_controllers = {}

    factory.connections = {}
    factory.connection_settings = {}
    factory.connection_indicators = {}

    return factory
end

local function create_factory_exterior(factory, building)
    local layout = factory.layout
    factory.outside_x = building.position.x
    factory.outside_y = building.position.y
    factory.outside_door_x = factory.outside_x + layout.outside_door_x
    factory.outside_door_y = factory.outside_y + layout.outside_door_y
    factory.outside_surface = building.surface

    ensure_exterior(factory)

    factory.outside_overlay_displays = {}
    factory.outside_port_markers = {}
    factory.overlay_signature = nil

    storage.factories_by_entity[building.unit_number] = factory
    script.register_on_object_destroyed(building)
    factory.building = building
    factory.building_quality = building.quality.name -- only to return the same item if the building vanishes
    factory.built = true
    placement_revision = placement_revision + 1
    factory.cut_ticket = nil
    factory.rebuild_unit = nil
    factory.platform_target = nil

    -- Decide first whether the factory may work here, so that an invalid placement never connects.
    set_factory_active_or_inactive(factory, true)
    factorissimo.recheck_factory_connections(factory)
    local neighbors = Adjacent.neighbor_buildings(factory) or {}
    factorissimo.recheck_adjacent_factory_connections(factory, neighbors)
    Passages.add(factory, neighbors)
    factorissimo.update_power_connection(factory)
    factorissimo.update_overlay(factory)
    build_factory_upgrades(factory)
    factorissimo.reset_factory_stats(factory)
    factorissimo.update_name_labels(factory)
    factorissimo.dispatch_changed()
    return factory
end

-- FACTORY MINING AND DECONSTRUCTION --

local function destroy_render_objects(ids)
    for _, render_id in pairs(ids or {}) do
        local object = rendering.get_object_by_id(render_id)
        if object then object.destroy() end
    end
end

local function cleanup_factory_exterior(factory)
    Passages.remove(factory)
    factorissimo.clear_factory_specialization(factory)
    factorissimo.cleanup_outside_energy_receiver(factory)
    factorissimo.cleanup_factory_roboport_exterior_chest(factory)

    factorissimo.disconnect_factory_connections(factory)
    destroy_render_objects(factory.outside_overlay_displays)
    factory.outside_overlay_displays = {}
    factory.overlay_signature = nil
    destroy_render_objects(factory.outside_port_markers)
    factory.outside_port_markers = {}
    if factory.building and factory.building.valid then factory.last_hull_unit = factory.building.unit_number end
    factory.building = nil
    factory.built = false
    placement_revision = placement_revision + 1
    factorissimo.dispatch_changed()
end

local sprite_path_translation = {
    virtual = "virtual-signal",
}
local function display_settings(factory, create)
    local controller = factory.inside_overlay_controller
    if controller and controller.valid then
        if create then return controller.get_or_create_control_behavior() end
        return controller.get_control_behavior(), controller.combinator_description
    end
    local pending = factory.display_repair
    if pending and pending.force and pending.force.valid and pending.force == factory.force then return pending, pending.description end
end

local function generate_factory_item_description(factory)
    local bound_to = {"item-description.bound-to", surface_localised_name(factory.inside_surface)}

    local params = {}
    local display = display_settings(factory, true)
    if display then
        for _, section in pairs(display.sections) do
            for _, filter in pairs(section.filters) do
                if filter.value and filter.value.name then
                    local sprite_type = sprite_path_translation[filter.value.type] or filter.value.type or "item"
                    table.insert(params, "[" .. sprite_type .. "=" .. filter.value.name .. "]")
                end
            end
        end
    end
    local params = table.concat(params, "\n")
    -- Paranoidal: the name of the factory (script/names.lua) heads the description.
    if factory.name then bound_to = {"", "[font=default-bold]" .. factory.name .. "[/font]\n", bound_to} end
    if params == "" then
        return bound_to
    else
        return {"", bound_to, "\n[font=heading-2]" .. params .. "[/font]"}
    end
end

local function interior_area(factory)
    local x, y = factory.inside_x, factory.inside_y
    local D = (factory.layout.inside_size + 8) / 2
    return {{x - D, y - D}, {x + D, y + D}}, x, y, D
end

--- Names of the tiles the layout itself places (and their frozen variants).
local function layout_tile_names(factory)
    local layout = factory.layout
    local mapping = get_tile_name_mapping(factory.inside_surface)
    local seen, names = {}, {}
    local tiles = prototypes.tile
    local function add(name)
        name = mapping[name] or name
        for _, candidate in pairs {name, name .. "-frozen"} do
            if not seen[candidate] and tiles[candidate] then
                seen[candidate] = true
                names[#names + 1] = candidate
            end
        end
    end
    add("out-of-map")
    for _, rect in pairs(layout.rectangles) do add(rect.tile) end
    for _, mosaic in pairs(layout.mosaics or {}) do add(mosaic.tile) end
    add(layout.connection_tile)
    return names
end

local function is_completely_empty(factory)
    -- An empty floor can still carry a named/configured room or a pending cut.
    if factory.name or factory.cut_ticket or (factory.stored_pollution or 0) > 0 then return false end
    for _, by_type in pairs(factory.connection_settings or {}) do
        for _, settings in pairs(by_type) do
            if next(settings) then return false end
        end
    end
    local behavior, description = display_settings(factory, false)
    if description and description ~= "" then return false end
    if behavior then
        if not behavior.enabled or behavior.sections_count > 1 then return false end
        for _, section in ipairs(behavior.sections) do
            if not section.active or section.group ~= "" or section.multiplier ~= 1 then return false end
            for _, filter in pairs(section.filters) do
                if filter.value then return false end
            end
        end
    end
    local roboport_upgrade = factory.roboport_upgrade
    if roboport_upgrade then
        for _, entity in pairs {roboport_upgrade.storage, roboport_upgrade.roboport} do
            if entity and entity.valid then
                for i = 1, entity.get_max_inventory_index() do
                    local inventory = entity.get_inventory(i)
                    if inventory and not inventory.is_empty() then return false end
                end
            end
        end
    end

    local surface = factory.inside_surface
    local area = interior_area(factory)

    -- Only our own empty infrastructure may be discarded. Collision masks do not tell ownership:
    -- character corpses and flying robots have no collisions, but can hold the player's items.
    local infrastructure = {}
    local function ignore(entity)
        if entity and entity.valid then infrastructure[entity.unit_number] = true end
    end
    ignore(factory.radar)
    ignore(factory._inside_power_pole)
    ignore(factory._distribution_power_pole)
    ignore(factory.inside_overlay_controller)
    if roboport_upgrade then
        ignore(roboport_upgrade.storage)
        ignore(roboport_upgrade.roboport)
        local hidden = roboport_upgrade.hidden_roboport
        if hidden and hidden.valid then
            for i = 1, hidden.get_max_inventory_index() do
                local inventory = hidden.get_inventory(i)
                if inventory then
                    for _, item in pairs(inventory.get_contents()) do
                        if item.name ~= "factory-hidden-construction-robot" then return false end
                    end
                end
            end
            ignore(hidden)
        end
    end
    for _, entity in pairs(surface.find_entities_filtered {area = area}) do
        if not (entity.unit_number and infrastructure[entity.unit_number]) then return false end
    end

    -- Tiles placed by players (concrete etc.) would be lost together with the interior.
    if surface.count_tiles_filtered {area = area, name = layout_tile_names(factory), invert = true, limit = 1} > 0 then
        return false
    end
    return true
end

--- Removes every reference to the factory, remembers its id as deleted and clears the table.
local function forget_factory(factory, context)
    placement_revision = placement_revision + 1
    factorissimo.clear_factory_lights(factory)
    local id, slot, surface = factory.id, floor_slot(factory), factory.inside_surface
    local index = surface and surface.valid and surface.index
    local floor_list = index and storage.surface_factories[index]
    if aliases[factory] then
        free_positions = {} -- legacy records may occupy more than one slot
    elseif index and slot and slot >= 1 and slot % 1 == 0 then
        free_positions[index] = math.min(free_positions[index] or 1, slot)
    end
    local key = work_key(factory)
    if key then
        local group = factory_groups[key % 4 + 1]
        if group[key] == factory then group[key] = nil end
        if custom_upgrades[key] == factory then custom_upgrades[key] = nil end
    end
    -- An inconsistent legacy ID must not evict the unrelated canonical room.
    local owns_id = id and (not storage.factories[id] or storage.factories[id] == factory)
    if owns_id then
        factorissimo.revoke_factory_views(id)
        factorissimo.dispatch_forget(id)
    end
    factorissimo.index_roboport_factory(factory, true)
    if context then
        -- One reverse index for the whole removal batch, including legacy aliases.
        for _, reference in ipairs(context.references[factory] or {}) do
            if reference.list[reference.key] == factory then reference.list[reference.key] = nil end
        end
        context.references[factory] = nil
    elseif not aliases[factory] and id and storage.factories[id] == factory and floor_list and floor_list[slot] == factory then
        storage.factories[id], floor_list[slot] = nil, nil
        if storage.saved_factories[id] == factory then storage.saved_factories[id] = nil end
        local unit = factory.last_hull_unit
        if unit and storage.factories_by_entity[unit] == factory then storage.factories_by_entity[unit] = nil end
    else
        local factory_lists = {storage.factories, storage.saved_factories, storage.factories_by_entity}
        for _, factory_list in pairs(storage.surface_factories) do factory_lists[#factory_lists + 1] = factory_list end
        for _, factory_list in pairs(factory_lists) do
            for k, f in pairs(factory_list) do
                if f == factory then factory_list[k] = nil end
            end
        end
    end

    -- https://github.com/notnotmelon/factorissimo-2-notnotmelon/issues/211
    if owns_id then
        storage.was_deleted = storage.was_deleted or {}
        storage.was_deleted[id] = true
    end

    aliases[factory], fallback_keys[factory] = nil, nil
    for k in pairs(factory) do factory[k] = nil end
end

local function occupied(entity)
    local kind = entity.type
    if kind == "character" then return true end
    if kind == "cargo-pod" then return entity.get_passenger() end
    if kind == "car" or kind == "spider-vehicle" then return entity.get_driver() or entity.get_passenger() end
    if kind == "locomotive" or kind == "cargo-wagon" or kind == "fluid-wagon" or kind == "artillery-wagon" then
        return entity.get_driver()
    end
end

local function has_player(surface, room)
    for _, player in pairs(game.players) do
        if player.physical_surface == surface and (not room or find_surrounding_factory(surface, player.physical_position) == room) then
            return true
        end
    end
    return false
end

local function cleanup_factory_interior(factory, context)
    factorissimo.clear_factory_specialization(factory)
    local surface = factory.inside_surface
    if surface and surface.valid then
        local area, x, y, D = interior_area(factory)
        -- A logged-off body may not be returned by an entity search, even on
        -- ordinary mining of a seemingly empty factory.
        if has_player(surface, factory) then return false end
        for _, e in pairs(surface.find_entities_filtered {area = area}) do
            if e.valid and (occupied(e) or not e.destroy()) then
                log("Factorissimo: retaining obstructed plot #" .. factory.id)
                return false
            end
        end
        if surface.count_entities_filtered {area = area, limit = 1} ~= 0 then return false end

        local out_of_map_tiles = {}
        add_tile_rect(out_of_map_tiles, "out-of-map", floor(x - D), floor(y - D), ceil(x + D) + 1, ceil(y + D) + 1)
        surface.set_tiles(out_of_map_tiles)

        -- Forget the chart of this factory's chunks only, instead of recharting the whole floor.
        local cx, cy = floor(x / 32), floor(y / 32)
        local chunk = {0, 0}
        for _, force in pairs(game.forces) do
            for dx = -2, 2 do
                for dy = -2, 2 do
                    chunk[1], chunk[2] = cx + dx, cy + dy
                    force.unchart_chunk(chunk, surface)
                end
            end
        end
    end

    forget_factory(factory, context)
    return true
end

local function packed_tags(factory)
    return {id = factory.id, factorissimo_pack = factory.pack_generation}
end

local function current_pack(factory, tags)
    return tags and tags.id == factory.id and tags.factorissimo_pack == factory.pack_generation
end

local function mark_packed(factory)
    -- Retire earlier tags even if the engine copied the LuaItem while moving the mining buffer.
    -- Legacy tokens and records both have no generation, so still match each other.
    factory.pack_generation = (factory.pack_generation or 0) + 1
    storage.saved_factories[factory.id] = factory
end

--- Drops the packed factory item on the ground. On refusal the saved room remains recoverable.
local function spill_packed_factory(factory, surface, position, quality, health)
    local items = surface.spill_item_stack {
        position = position,
        stack = {
            name = factory.layout.name .. "-instantiated",
            tags = packed_tags(factory),
            quality = quality,
            health = health,
            count = 1,
            custom_description = generate_factory_item_description(factory)
        },
        enable_looted = false,
        force = nil,
        allow_belts = false,
        max_radius = 0,
        use_start_position_on_failure = true
    }
    local ground = items[1]
    local item = ground and ground.valid and ground.stack.item
    if item and item.valid then
        factory.item = item
        return ground
    end
    log("Factorissimo: packed item could not be dropped for factory #" .. factory.id .. "; room kept for recovery")
end

-- How players pick up factories
-- Working factory buildings don't return items, so we have to manually give the player an item
factorissimo.on_event({
    defines.events.on_player_mined_entity,
    defines.events.on_robot_mined_entity,
    defines.events.on_space_platform_mined_entity
}, function(event)
    local entity = event.entity
    if not entity.valid or not has_layout(entity.name) then return end

    local factory = get_factory_by_building(entity)
    if not factory then return end
    cleanup_factory_exterior(factory)

    local buffer = event.buffer
    buffer.clear()
    local plain = factory.layout.name
    if is_completely_empty(factory) then
        -- Do not forget the last recoverable record until the mining buffer has accepted the hull.
        local stack = {name = plain, count = 1, quality = entity.quality, health = entity.health / entity.max_health}
        if buffer.insert(stack) == 1 then
            if cleanup_factory_interior(factory) then return end
            buffer.clear() -- cleanup refused: pay exactly one packed hull instead
        end
    end

    mark_packed(factory)
    local inserted = buffer.insert {
        name = factory.layout.name .. "-instantiated",
        count = 1,
        tags = packed_tags(factory),
        custom_description = generate_factory_item_description(factory),
        quality = entity.quality,
        health = entity.health / entity.max_health
    }
    if inserted == 0 then
        spill_packed_factory(factory, entity.surface, entity.position, entity.quality.name, entity.health / entity.max_health)
    else
        factory.item = buffer[1].item
    end
end, building_filters)

local function prevent_factory_mining(entity)
    local factory = storage.factories_by_entity[entity.unit_number]
    if not factory then return end
    local replacement = entity.surface.create_entity {
        name = entity.name,
        position = entity.position,
        force = entity.force,
        quality = entity.quality,
        raise_built = false,
        create_build_effect_smoke = false,
        player = entity.last_user
    }
    if not replacement then return end
    replacement.health = entity.health
    storage.factories_by_entity[entity.unit_number] = nil
    storage.factories_by_entity[replacement.unit_number] = factory
    script.register_on_object_destroyed(replacement)
    factory.building = replacement
    factory.cut_ticket = nil
    factory.overlay_signature = nil
    factorissimo.update_overlay(factory)
    factorissimo.update_name_labels(factory)
    if #factory.outside_port_markers ~= 0 then
        factory.outside_port_markers = {}
        factorissimo.toggle_port_markers(factory)
    end
    factorissimo.create_flying_text {position = replacement.position, text = {"factory-cant-be-mined"}}
    return true
end

local fake_robots = {["repair-block-robot"] = true} -- Modded construction robots with heavy control scripting
factorissimo.on_event(defines.events.on_robot_pre_mined, function(event)
    local entity = event.entity
    if not entity.valid then return end
    if has_layout(entity.name) and event.robot.valid and fake_robots[event.robot.name] then
        if prevent_factory_mining(entity) then entity.destroy() end
    end
end, building_filters)

-- Cancelling a cut revokes the transfer, even if the same factory is packed later.
factorissimo.on_event(defines.events.on_cancelled_deconstruction, function(event)
    local entity = event.entity
    if not entity.valid or not has_layout(entity.name) then return end
    local factory = storage.factories_by_entity[entity.unit_number]
    if factory and factory.building == entity then factory.cut_ticket = nil end
end, building_filters)

-- How biters pick up factories
-- Too bad they don't have hands
factorissimo.on_event(defines.events.on_entity_died, function(event)
    local entity = event.entity
    if not entity.valid or not has_layout(entity.name) then return end
    local factory = get_factory_by_building(entity)
    if not factory then return end

    factory.cut_ticket = nil
    mark_packed(factory)
    cleanup_factory_exterior(factory)

    local spilled = spill_packed_factory(factory, entity.surface, entity.position, entity.quality.name)
    if spilled then entity.force.print {"factory-killed-by-biters", spilled.gps_tag} end
end, building_filters)

-- The binding of the dead building is kept until here; it is dropped in on_object_destroyed afterwards.
factorissimo.on_event(defines.events.on_post_entity_died, function(event)
    if not (event.ghost and event.ghost.valid) or not event.unit_number or not has_layout(event.prototype.name) then return end
    local factory = storage.factories_by_entity[event.unit_number]
    if not factory or not factory.id or storage.saved_factories[factory.id] ~= factory then return end
    factory.rebuild_unit = event.unit_number
    local tags = event.ghost.tags or {}
    tags.id = factory.id
    tags.factorissimo_action = "rebuild"
    tags.factorissimo_ticket = factory.rebuild_unit
    event.ghost.tags = tags
end, {{filter = "type", type = BUILDING_TYPE}})

-- A factory building vanished without any event (another mod destroyed it silently).
-- Keep the interior and drop the packed item where the building stood.
local function rescue_orphaned_factory(factory)
    local surface = factory.outside_surface
    if not (factory.inside_surface and factory.inside_surface.valid) then
        -- Nothing is left to keep.
        cleanup_factory_exterior(factory)
        forget_factory(factory)
        return
    end
    factory.cut_ticket = nil
    mark_packed(factory)
    cleanup_factory_exterior(factory)
    if not (surface and surface.valid) then return end -- recoverable with /give-lost-factory-buildings
    local quality = factory.building_quality
    if quality and not prototypes.quality[quality] then quality = nil end
    local spilled = spill_packed_factory(factory, surface, {factory.outside_x, factory.outside_y}, quality)
    if spilled and factory.force and factory.force.valid then
        factory.force.print {"factory-killed-by-biters", spilled.gps_tag}
    end
end

factorissimo.on_event(defines.events.on_object_destroyed, function(event)
    if event.type ~= defines.target_type.entity then return end
    local by_entity = storage.factories_by_entity
    if not by_entity then return end
    local unit_number = event.useful_id
    local factory = by_entity[unit_number]
    if not factory then return end
    by_entity[unit_number] = nil
    if factory.built and factory.layout and not (factory.building and factory.building.valid) then
        rescue_orphaned_factory(factory)
    end
end)

factorissimo.on_event(factorissimo.events.on_init(), function()
    for _, factory in pairs(storage.factories) do
        if factory.built and factory.layout and factory.id and not (factory.building and factory.building.valid) then
            factory.cut_ticket = nil
            if storage.saved_factories[factory.id] ~= factory then mark_packed(factory) end
            cleanup_factory_exterior(factory)
        end
    end
end)

-- SURFACE CLEARING AND DELETION --

local BPSB = "blueprint-sandboxes"
local sandboxes_active = script.active_mods[BPSB] ~= nil

-- Only the owner can identify a renamed lab. Never authorize a floor or lookalike by name.
-- The statistics pass already invalidates placements at synchronous callbacks. Numeric keys
-- cache root surface answers there; room tables key the completed parent paths.
local function is_sandbox_surface(surface, placements)
    local index = surface.index
    if not sandboxes_active or storage.surface_factories[index] then return false end
    if placements and placements[index] ~= nil then return placements[index] end
    local api = remote.interfaces[BPSB]
    local lab = api and api.is_lab_surface and remote.call(BPSB, "is_lab_surface", index) == true or false
    if placements then placements[index] = lab end
    return lab
end

--- Whether the position is in a sandbox, also through factories built inside factories.
function is_inside_sandbox(surface, position, follow_placement, batch)
    if not sandboxes_active then return false end
    local seen, placements, lab
    if follow_placement and batch then
        placements = batch.placements or {}
        batch.placements = placements
    end
    -- Floors may be shared or named after a former placement. Follow this room only.
    while storage.surface_factories[surface.index] do
        local factory = position and find_surrounding_factory(surface, position)
        if not (factory and factory.built) then return false end
        if placements and placements[factory] ~= nil then
            lab = placements[factory]
            break
        end
        seen = seen or {}
        if seen[factory] then return false end
        seen[factory] = true
        local building = follow_placement and factory.building
        local live = building and building.valid
        surface = live and building.surface or factory.outside_surface
        if not (surface and surface.valid) then return false end
        position = live and building.position or {x = factory.outside_x, y = factory.outside_y}
    end
    if lab == nil then lab = is_sandbox_surface(surface, placements) end
    if placements and seen then
        for parent in pairs(seen) do placements[parent] = lab end
    end
    return lab
end
factorissimo.is_inside_sandbox = is_inside_sandbox

-- A linked container only exposes a shared inventory. Its removal does not prove that
-- the item is discarded, so never infer a packed-interior purge from a linked terminal.
local LOCAL_STORAGE_TYPES = {"container", "logistic-container", "infinity-container", "item-entity",
    "car", "spider-vehicle", "cargo-wagon", "character-corpse", "inserter", "assembling-machine", "furnace",
    "roboport", "construction-robot", "logistic-robot", "transport-belt", "underground-belt", "linked-belt",
    "splitter", "lane-splitter", "loader", "loader-1x1"}
local BELTS = {['transport-belt'] = true, ['underground-belt'] = true, ['linked-belt'] = true,
    splitter = true, ['lane-splitter'] = true, loader = true, ['loader-1x1'] = true}

local function is_packed_item_of(item, factory)
    if not (item and item.valid and factory.layout and item.name == factory.layout.name .. "-instantiated") then
        return false
    end
    return current_pack(factory, item.tags)
end

-- A real packed stack can represent this room only if no other live stack holds its bound item.
-- Mining/transport may leave a current token temporarily unbound; legacy nil/nil generations still match.
local function saved_factory_of_stack(stack)
    if not (stack and stack.valid_for_read and stack.is_item_with_tags) then return end
    local tags = stack.tags
    local factory = tags and tags.id and storage.saved_factories[tags.id]
    if not (factory and not factory.built and factory.layout and stack.name == factory.layout.name .. "-instantiated"
        and current_pack(factory, tags)) then return end
    local bound = factory.item
    if bound ~= stack.item and is_packed_item_of(bound, factory) then
        local other = bound.item_stack
        if other and other.valid_for_read and other.item == bound then return end
    end
    return factory
end
factorissimo.saved_factory_of_stack = saved_factory_of_stack

--- IDs of packed factories with local items in the disposal area (whole surface without area).
local function packed_factory_ids(surface, area, scan, carrier, parent)
    local ids = {}
    local saved = storage.saved_factories
    if not next(saved) then return ids end
    local function note(stack, holder)
        if not (stack and stack.valid_for_read and stack.is_item_with_tags) then return end
        local tags = stack.tags
        local id = tags and tags.id
        local factory = id and saved[id]
        if not (factory and factory.layout and stack.name == factory.layout.name .. "-instantiated" and current_pack(factory, tags)) then return end
        -- Use placement's generation and live-stack check, including a moved/unbound token.
        -- A competing bound copy cannot transfer its room. Discarding just the copy is safe.
        if saved_factory_of_stack(stack) ~= factory then
            if scan and scan.transfer then scan.conflict = true end
            return
        end
        if scan then
            local item = stack.item
            if not (item and item.valid) or (scan.items[id] and scan.items[id] ~= item) then scan.conflict = true; return end
            scan.items[id] = item
            if scan.holders then scan.holders[id] = {entity = holder, parent = parent} end
        end
        ids[id] = true
    end
    local carriers = carrier and {carrier} or surface.find_entities_filtered {area = area, type = LOCAL_STORAGE_TYPES}
    for _, entity in pairs(carriers) do
        if entity.type == "item-entity" then
            note(entity.stack, entity)
        elseif BELTS[entity.type] then
            for index = 1, entity.get_max_transport_line_index() do
                local line = entity.get_transport_line(index)
                if line and line.valid and line.get_item_count() > 0 then
                    for _, item in ipairs(line.get_detailed_contents()) do note(item.stack, entity) end
                end
            end
        elseif entity.type == "inserter" then
            note(entity.held_stack, entity)
        elseif entity.type ~= "linked-container" and entity.type ~= "character" then
            -- Only local inventories; never infer possession from a linked terminal.
            for index = 1, entity.get_max_inventory_index() do
                local inventory = entity.get_inventory(index)
                if inventory and not inventory.is_empty() then
                    for i = 1, #inventory do note(inventory[i], entity) end
                end
            end
        end
    end
    return ids
end

local function same_surface(surface, index)
    return surface and surface.valid and surface.index == index
end

-- A short-lived index for one synchronous bulk deletion. No saved nesting graph to keep in sync.
local function removal_context()
    local context = {factories = {}, children = {}, references = {}}
    local lists = {storage.factories, storage.saved_factories, storage.factories_by_entity}
    for _, list in pairs(storage.surface_factories) do lists[#lists + 1] = list end
    for _, list in ipairs(lists) do
        for key, factory in pairs(list) do
            local refs = context.references[factory] or {}
            context.references[factory] = refs
            refs[#refs + 1] = {list = list, key = key}
        end
    end
    for key, child in pairs(storage.factories) do
        -- The first reference is from storage.factories. Retain all references
        -- for cleanup, but visit each distinct room only once, in first-seen order.
        if context.references[child][1].key ~= key then goto continue end
        context.factories[#context.factories + 1] = child
        local hull = child.building
        local live = hull and hull.valid
        local surface = live and hull.surface or child.outside_surface
        if child.built and surface and surface.valid then
            local parent = find_surrounding_factory(surface, live and hull.position or {x = child.outside_x, y = child.outside_y})
            if parent and parent ~= child and parent.inside_surface == surface then
                local children = context.children[parent] or {}
                context.children[parent] = children
                children[#children + 1] = child
            end
        end
        ::continue::
    end
    return context
end

-- Discover the entire tree before removing any carrier. A floor can hold rooms of
-- different owners; neither deletion nor a lab handover may select the whole floor.
local function room_tree(roots, context, packed, scan)
    local list, seen = {}, {}
    local function add(room)
        if room and room.layout and not seen[room] then
            seen[room] = true
            list[#list + 1] = room
        end
    end
    for _, room in ipairs(roots) do add(room) end
    local i = 1
    while list[i] do
        local room = list[i]
        for _, child in ipairs(context.children[room] or {}) do add(child) end
        if packed and room.inside_surface and room.inside_surface.valid then
            for id in pairs(packed_factory_ids(room.inside_surface, (interior_area(room)), scan, nil, room)) do
                add(storage.saved_factories[id])
            end
        end
        i = i + 1
    end
    return list
end

-- Never infer a transfer from an arbitrary hull.force write. Only the two owners
-- of this lab and live, locally bound packed tokens participate. A room on the
-- same floor or a packed room whose old hull stood here is not evidence.
local function lab_roots(surface, scan)
    if not (surface and surface.valid and is_sandbox_surface(surface)) then return end
    local roots = {}
    for _, hull in pairs(surface.find_entities_filtered {type = BUILDING_TYPE}) do
        if has_layout(hull.name) then
            local room = storage.factories_by_entity[hull.unit_number]
            if not (room and room.built and room.building == hull) then return end
            roots[#roots + 1] = room
        end
    end
    for id in pairs(packed_factory_ids(surface, nil, scan)) do roots[#roots + 1] = storage.saved_factories[id] end
    return roots
end

-- A foreign machine can share a floor. A foreign or displaced helper referenced
-- by the room cannot: the transfer would leave the room operating across forces.
local function transferable_helpers(room, owners, destination)
    local u = room.roboport_upgrade or {}
    local function owned(entity)
        return entity.force == destination or owners[entity.force_index]
    end
    local radius = (room.layout.inside_size + 8) / 2
    for _, entity in pairs {room.radar, room._inside_power_pole, room._distribution_power_pole,
        room.inside_overlay_controller, u.roboport, u.hidden_roboport, u.storage, room.power_station and room.power_station.helper} do
        if entity.valid then
            if not owned(entity) or entity.surface ~= room.inside_surface then return false end
            local p = entity.position
            if math.abs(p.x - room.inside_x) > radius or math.abs(p.y - room.inside_y) > radius then return false end
        end
    end
    if room.built then
        for _, entity in pairs {room.outside_energy_receiver, room.global_electric_network_pole, u.requester, u.ejector} do
            if entity.valid then
                if not owned(entity) or entity.surface ~= room.outside_surface then return false end
                local p = entity.position
                if p.x ~= room.outside_x or p.y ~= room.outside_y then return false end
            end
        end
    end
    return true
end

local function plan_lab(plan, batch)
    local surface, owners, destination = plan.surface, plan.owners, plan.destination
    if not (destination and destination.valid and type(owners) == "table") then return false end
    local roots = lab_roots(surface, batch)
    if not roots or batch.surfaces[surface.index] then return false end
    batch.surfaces[surface.index] = true
    if roots[1] and not batch.context then batch.context = removal_context() end
    local rooms = room_tree(roots, batch.context, true, batch)
    if batch.conflict then return false end
    local selected, entities = {}, {}
    for _, room in ipairs(rooms) do
        local owner, hull = room.force, room.building
        if not (owner and owner.valid and (owners[owner.index] or owner == destination)
            and room.inside_surface and room.inside_surface.valid and not room.removing and not batch.seen[room]) then return false end
        batch.seen[room] = true
        if room.built and not (hull and hull.valid and (hull.force == owner or hull.force == destination)
            and storage.factories_by_entity[hull.unit_number] == room and hull.surface == room.outside_surface
            and hull.position.x == room.outside_x and hull.position.y == room.outside_y) then return false end
        if not transferable_helpers(room, owners, destination) then return false end
        selected[room] = true
    end
    local function collect(source, area)
        for _, entity in pairs(source.find_entities_filtered {area = area}) do
            if entity.type == BUILDING_TYPE and has_layout(entity.name) and not selected[storage.factories_by_entity[entity.unit_number]] then
                return false
            end
            if owners[entity.force_index] and entity.force ~= destination and entity.type ~= "character"
                and entity.type ~= "linked-container" then entities[#entities + 1] = entity end
        end
        return true
    end
    if not collect(surface) then return false end
    for _, room in ipairs(rooms) do
        if not collect(room.inside_surface, interior_area(room)) then return false end
    end
    plan.rooms, plan.entities = rooms, entities
    return true
end

-- Even a transfer back to the original force invalidates a queued copy. Older jobs
-- lack a revision, so leave this field nil until the first actual handover.
local function transfer_owner(room, destination)
    if room.force == destination then return end
    room.owner_revision = (room.owner_revision or 0) + 1
    room.cut_ticket = nil -- revoke the old selection, but never reuse its sequence number
    room.display_repair = nil
    room.force = destination
end

-- All participating labs are resolved in a single synchronous call. In particular no
-- custom upgrade callback can run between validating lab A and validating lab B.
function factorissimo.rebind_sandbox_labs(plans)
    if not (storage.factories and storage.surface_factories and storage.saved_factories and storage.factories_by_entity) then return false end
    local batch = {transfer = true, seen = {}, surfaces = {}, items = {}}
    for _, plan in ipairs(plans) do if not plan_lab(plan, batch) then return false end end
    for _, plan in ipairs(plans) do
        for _, room in ipairs(plan.rooms) do
            factorissimo.stop_factory_requests(room)
            factorissimo.clear_factory_specialization(room)
            Passages.remove(room)
            factorissimo.disconnect_exterior_power(room)
        end
    end
    if next(batch.seen) then placement_revision = placement_revision + 1 end
    for _, plan in ipairs(plans) do
        for _, entity in ipairs(plan.entities) do
            if entity.valid and plan.owners[entity.force_index] then entity.force = plan.destination end
        end
        for _, room in ipairs(plan.rooms) do
            transfer_owner(room, plan.destination)
            if not room.built then room.item = batch.items[room.id] end
        end
    end
    for _, plan in ipairs(plans) do
        for _, room in ipairs(plan.rooms) do
            set_factory_active_or_inactive(room)
            build_factory_upgrades(room)
            if room.built then
                factorissimo.recheck_factory_connections(room, nil, nil, true)
                Passages.add(room)
                factorissimo.update_power_connection(room)
                factorissimo.reset_factory_stats(room)
                factorissimo.update_name_labels(room)
            end
        end
    end
    if next(batch.seen) then
        factorissimo.dispatch_ownership_changed()
        factorissimo.refresh_view_permissions()
    end
    return true
end

function factorissimo.rebind_sandbox_lab(surface, owners, destination)
    return factorissimo.rebind_sandbox_labs {{surface = surface, owners = owners, destination = destination}}
end

local function evacuate_room(room, banned, context)
    local surface = room.inside_surface
    if not (surface and surface.valid) then return true end
    local area = interior_area(room)
    for _, body in pairs(surface.find_entities_filtered {area = area, type = "character"}) do
        if body.valid then
            if context then context.evacuated = true end
            if not factorissimo.external_rooms.evacuate_character(body, banned) then return false end
        end
    end
    -- Disconnected bodies may not be enumerated as entities.
    for _, player in pairs(game.players) do
        if player.physical_surface == surface and find_surrounding_factory(surface, player.physical_position) == room then
            if not player.connected or player.character then return false end
            if context then context.evacuated = true end
            local home = game.get_surface(1)
            if not (home and home.index ~= banned and player.controller_type ~= defines.controllers.remote
                and player.teleport(player.force.get_spawn_position(home), home) and player.valid and player.physical_surface == home) then return false end
        end
    end
    return true
end

local function preflight_rooms(rooms, context)
    for _, room in ipairs(rooms) do
        if not room.layout or not evacuate_room(room, context.banned, context) or not room.layout then
            log("Factorissimo: purge refused, occupied room #" .. tostring(room.id))
            return false
        end
    end
    -- A later evacuation can synchronously affect an earlier room.
    for _, room in ipairs(rooms) do
        if not room.layout or not room.removing then return false end
        local hull, surface = room.building, room.inside_surface
        if room.built and not (hull and hull.valid and hull.can_be_destroyed()) then return false end
        if surface and surface.valid then
            if has_player(surface, room) then return false end
            for _, entity in pairs(surface.find_entities_filtered {area = interior_area(room)}) do
                if occupied(entity) or not entity.can_be_destroyed() then
                    log("Factorissimo: purge refused, obstructed room #" .. room.id)
                    return false
                end
            end
        end
    end
    return true
end

local function purge_rooms(rooms, context)
    for i = #rooms, 1, -1 do
        local room = rooms[i]
        if not room.layout then return false end
        if room.built then
            local hull = room.building
            -- Never leave a live, unregistered child when a later removal refuses.
            if hull and hull.valid and hull ~= context.destroying and not hull.destroy() then return false end
            cleanup_factory_exterior(room)
        end
        if not cleanup_factory_interior(room, context) then
            if not storage.saved_factories[room.id] then mark_packed(room) end
            return false
        end
    end
    return true
end

-- A teleport callback can move a token out of a chest or a nested hull out of the
-- disposal area. Rebuild only after an evacuation, before the first destructive step.
local function revalidate_disposal(rooms, roots, context, packed, scan, carrier)
    local current = {items = {}, holders = carrier and {} or nil}
    if scan.source then
        if not scan.source.valid or (carrier and (not carrier.valid or carrier.surface ~= scan.source)) then return end
        packed_factory_ids(scan.source, nil, current, carrier)
    end
    local fresh = removal_context()
    fresh.banned, fresh.destroying = context.banned, context.destroying
    local found = room_tree(roots, fresh, packed, current)
    if current.conflict or #found ~= #rooms then return end
    for id, item in pairs(scan.items) do if current.items[id] ~= item then return end end
    for id, item in pairs(current.items) do if scan.items[id] ~= item then return end end
    local expected = {}
    for _, room in ipairs(rooms) do expected[room] = true end
    for _, room in ipairs(found) do
        if not expected[room] or storage.factories[room.id] ~= room then return end
        local hull = room.building
        if room.built then
            if hull.surface ~= room.outside_surface or hull.position.x ~= room.outside_x or hull.position.y ~= room.outside_y then return end
        elseif not current.items[room.id] then return end
    end
    if carrier then scan.holders = current.holders end
    return fresh
end

-- script_raised_destroy runs synchronously. A listener can take the packed item,
-- move a child or place a new hull after preflight. Recheck only the affected plots;
-- never issue a second evacuation from inside this destructive phase.
local function intact_after_destroy(rooms, roots, scan, destroyed_root)
    local selected, discarded, current = {}, {}, {items = {}, holders = {}}
    for _, room in ipairs(rooms) do selected[room] = true end
    if scan.source then
        for _, root in ipairs(roots) do
            if root.built or storage.saved_factories[root.id] ~= root then return false end
            discarded[root] = true
        end
    end
    for _, room in ipairs(rooms) do
        if not room.removing or not room.layout or storage.factories[room.id] ~= room then return false end
        local hull, surface = room.building, room.inside_surface
        if room == destroyed_root then
            if not room.built or (hull and hull.valid) then return false end
        elseif room.built and not (hull and hull.valid and hull.can_be_destroyed() and storage.factories_by_entity[hull.unit_number] == room
            and hull.surface == room.outside_surface and hull.position.x == room.outside_x and hull.position.y == room.outside_y) then return false end
        if surface and surface.valid then
            if has_player(surface, room) then return false end
            local area = interior_area(room)
            for _, entity in pairs(surface.find_entities_filtered {area = area}) do
                if occupied(entity) or not entity.can_be_destroyed() then return false end
                if entity.type == BUILDING_TYPE and has_layout(entity.name)
                    and not selected[storage.factories_by_entity[entity.unit_number]] then return false end
            end
            packed_factory_ids(surface, area, current, nil, room)
        end
    end
    if current.conflict then return false end
    for id, item in pairs(current.items) do
        local old, holder = scan.holders[id], current.holders[id]
        if scan.items[id] ~= item or not old or old.entity ~= holder.entity or old.parent ~= holder.parent then return false end
    end
    for id, item in pairs(scan.items) do
        if not discarded[storage.saved_factories[id]] and current.items[id] ~= item then return false end
    end
    return true
end

-- Keep the pre-event identity even if a listener moves both a hull and its record.
local function snapshot_disposal(rooms)
    local before = {}
    for i, room in ipairs(rooms) do
        local hull = room.built and room.building
        before[i] = {id = room.id, force = room.force, generation = room.pack_generation, hull = hull, hull_force = hull and hull.force,
            surface = room.inside_surface, x = room.inside_x, y = room.inside_y,
            outside = room.outside_surface, ox = room.outside_x, oy = room.outside_y}
    end
    return before
end

local function same_disposal(rooms, before, scan, destroyed_root)
    for i, room in ipairs(rooms) do
        local old = before[i]
        if not room.layout or room.id ~= old.id or room.force ~= old.force or room.pack_generation ~= old.generation
            or room.inside_surface ~= old.surface or room.inside_x ~= old.x or room.inside_y ~= old.y
            or room.outside_surface ~= old.outside or room.outside_x ~= old.ox or room.outside_y ~= old.oy then return false end
        if room.built then
            if room ~= destroyed_root and not (old.hull and old.hull.valid and room.building == old.hull
                and old.hull.force == old.hull_force) then return false end
        elseif old.hull or storage.saved_factories[room.id] ~= room
            or room.item and room.item.valid and room.item ~= scan.items[room.id] then return false end
    end
    return true
end

-- On 2.1 a destroyed chest or ground entity may still expose a readable LuaItem
-- until the event unwinds. Its old slot is already invalid, just as on a transfer.
-- Wait once for the exact item to expire. Never keep a room locked across ticks.
factorissimo.register_delayed_function("factory_confirm_discard", function(rooms, roots, scan, before)
    for _, room in ipairs(rooms) do if room.removing or not room.layout then return end end
    for _, root in ipairs(roots) do if scan.items[root.id].valid then return end end
    if not same_disposal(rooms, before, scan) then return end
    for _, room in ipairs(rooms) do room.removing = true end
    if intact_after_destroy(rooms, roots, scan) then purge_rooms(rooms, removal_context()) end
    for _, room in ipairs(rooms) do room.removing = nil end
end)

local function dispose(roots, context, packed, scan, carrier, check_only)
    local rooms = room_tree(roots, context, packed, scan)
    if scan.conflict then return false end
    for _, room in ipairs(rooms) do if room.removing then return false end end
    -- Evacuation raises synchronous events. No nested request may dispose of
    -- the same room while the first one is still checking its occupants.
    for _, room in ipairs(rooms) do room.removing = true end
    local done = preflight_rooms(rooms, context)
    if done and context.evacuated then
        context = revalidate_disposal(rooms, roots, context, packed, scan, carrier)
        done = context ~= nil
    end
    if done and carrier then
        done = carrier.valid and carrier.to_be_deconstructed() and carrier.can_be_destroyed() and not occupied(carrier)
        if done then
            if BELTS[carrier.type] then
                for i = 1, carrier.get_max_transport_line_index() do carrier.get_transport_line(i).clear() end
            end
            -- Separate LuaEntity handles for the same hull no longer compare equal after destroy.
            local destroyed_root = roots[1].building == carrier and roots[1] or nil
            local before = snapshot_disposal(rooms)
            done = carrier.destroy {raise_destroy = true} and same_disposal(rooms, before, scan, destroyed_root)
                and intact_after_destroy(rooms, roots, scan, destroyed_root)
            if done and scan.source then
                for _, root in ipairs(roots) do
                    if scan.items[root.id].valid then
                        factorissimo.execute_later("factory_confirm_discard", 1, rooms, roots, scan, before)
                        done = false -- the carrier is gone, but destruction of its contents is not confirmed yet
                        break
                    end
                end
            end
        end
    end
    if done and not check_only then done = purge_rooms(rooms, context) end
    for _, room in ipairs(rooms) do
        room.removing = nil
        if not done and room.layout and room.built and not (room.building and room.building.valid) then
            rescue_orphaned_factory(room)
        end
    end
    return done
end

function destroy_factory_with_interior(factory, purge_packed, context)
    if factory.removing or not factory.layout then return false end
    if not context then context = removal_context(); context.destroying = factory.building end
    return dispose({factory}, context, purge_packed, {items = {}})
end

-- Queued surface deletion can still be refused by the engine: only preflight here.
-- For individual god-mode orders own the destructive step as well, before belt clearing.
function factorissimo.prepare_sandbox_removal(surface, carrier)
    if not (surface and surface.valid and storage.factories and storage.saved_factories) then return false end
    local scan, roots = {items = {}}, {}
    if carrier then
        if not (carrier.valid and carrier.surface == surface and is_inside_sandbox(surface, carrier.position)) then return false end
        if occupied(carrier) then return false end
        if carrier.type == "linked-container" then return true end
        scan.holders = {}
        if has_layout(carrier.name) then
            local room = storage.factories_by_entity[carrier.unit_number]
            if not (room and room.built and room.building == carrier) then return false end
            roots[1] = room
        elseif next(storage.saved_factories) then
            for _, kind in ipairs(LOCAL_STORAGE_TYPES) do
                if kind == carrier.type then
                    scan.source = surface
                    for id in pairs(packed_factory_ids(surface, nil, scan, carrier)) do roots[#roots + 1] = storage.saved_factories[id] end
                    break
                end
            end
        end
    else
        scan.source = surface
        roots = lab_roots(surface, scan)
        if not roots or surface.count_entities_filtered {type = "character", limit = 1} ~= 0 then return false end
    end
    if scan.conflict then return false end
    if not roots[1] then return true end
    local context = removal_context()
    if not carrier then context.banned = surface.index end
    return dispose(roots, context, true, scan, carrier, not carrier)
end

--- Called before `surface` is cleared or deleted.
local function on_surface_removal(surface)
    if storage.last_floor_reset and storage.last_floor_reset.surface == surface then storage.last_floor_reset = nil end
    if not storage.factories then return end
    local index = surface.index
    local sandbox = is_sandbox_surface(surface)
    local context = removal_context()
    context.banned = index

    -- Re-read the actual carriers when a queued clear/delete becomes irreversible.
    local roots = {}
    local scan = {items = {}}
    if sandbox then
        scan.source = surface
        for id in pairs(packed_factory_ids(surface, nil, scan)) do roots[#roots + 1] = storage.saved_factories[id] end
    end

    -- Interiors on this surface are lost. Buildings elsewhere become plain factory items again.
    if storage.surface_factories[index] then
        for _, factory in ipairs(context.factories) do
            if factory.layout and same_surface(factory.inside_surface, index) then
                if not evacuate_room(factory, index) then
                    log("Factorissimo: engine surface removal pending, evacuation unconfirmed for room #" .. factory.id)
                end
                local building = factory.building
                local outside_surface = factory.outside_surface
                if factory.built then
                    cleanup_factory_exterior(factory)
                    if building and building.valid and outside_surface and outside_surface.valid and outside_surface.index ~= index then
                        local position, quality = building.position, building.quality
                        building.destroy()
                        outside_surface.spill_item_stack {
                            position = position,
                            stack = {name = factory.layout.name, count = 1, quality = quality.name},
                            enable_looted = true,
                            allow_belts = false,
                            use_start_position_on_failure = true,
                        }
                    end
                end
                forget_factory(factory, context)
            end
        end
        storage.surface_factories[index], free_positions[index] = nil, nil
    end

    -- Buildings standing on this surface vanish with it, and so do their interiors. Outside sandboxes packed
    -- factories are kept (their items may be anywhere; /give-lost-factory-buildings returns lost ones).
    local touched_floors = {}
    for _, factory in ipairs(context.factories) do
        if factory.layout and factory.built and same_surface(factory.outside_surface, index) then
            local inside_surface = factory.inside_surface
            if inside_surface and inside_surface.valid then touched_floors[inside_surface.index] = inside_surface end
            roots[#roots + 1] = factory
        end
    end
    if roots[1] and not dispose(roots, context, sandbox, scan) then
        log("Factorissimo: incomplete surface cleanup; retaining surviving room records for recovery")
    end

    -- Floors that are left without any factory (for example of a removed sandbox) are deleted.
    for floor_index, floor_surface in pairs(touched_floors) do
        local factories = storage.surface_factories[floor_index]
        if floor_index ~= index and floor_surface.valid and not (factories and next(factories))
            and not has_player(floor_surface) and floor_surface.count_entities_filtered {type = "character", limit = 1} == 0 then
            storage.surface_factories[floor_index], free_positions[floor_index] = nil, nil
            game.delete_surface(floor_surface)
        end
    end
end

factorissimo.on_event({defines.events.on_pre_surface_cleared, defines.events.on_pre_surface_deleted}, function(event)
    local surface = game.get_surface(event.surface_index)
    if surface then on_surface_removal(surface) end
end)

-- A script destroyed the building. Deconstruction by script (god mode of Blueprint Sandboxes and similar)
-- returns an item bound to that room, even if it is empty. Inside a sandbox the factory
-- is deleted completely, with the factories built inside it. Any other destruction by script is
-- undone by rebuilding the factory building.
factorissimo.on_event(defines.events.script_raised_destroy, function(event)
    local entity = event.entity
    if not entity.valid or not has_layout(entity.name) then return end
    local factory = storage.factories_by_entity[entity.unit_number]
    if not factory or not factory.layout or factory.removing then return end

    if not entity.to_be_deconstructed() then
        prevent_factory_mining(entity)
        return
    end

    if is_inside_sandbox(entity.surface, entity.position) then
        if not destroy_factory_with_interior(factory, true) then
            log("Factorissimo: sandbox removal refused; awaiting hull destruction/recovery")
        end
        return
    end

    cleanup_factory_exterior(factory)
    mark_packed(factory)
    spill_packed_factory(factory, entity.surface, entity.position, entity.quality.name, entity.health / entity.max_health)
end, building_filters)

-- FACTORY PLACEMENT AND INITALIZATION --

local function create_fresh_factory(entity)
    local layout = remote_api.create_layout(entity.name, factory_quality())
    local factory = create_factory_interior(layout, entity)
    create_factory_exterior(factory, entity)
    return factory
end

-- A cut/rebuild can use a plain hull. Unbind the outstanding packed item only after attachment.
local function clear_redundant_packed_item(factory)
    local item = factory.item
    factory.item = nil
    if not is_packed_item_of(item, factory) then return end
    item.tags = {}
    item.custom_description = item.prototype.localised_description

    -- Only replace the slot that still owns this exact token. A tagless
    -- packed hull already behaves like a plain hull if its slot is unavailable.
    local item_stack = item.valid and item.item_stack
    if not (item_stack and item_stack.valid_for_read and item_stack.item == item) then return end

    item_stack.set_stack {
        name = item.name:gsub("%-instantiated$", ""),
        count = item_stack.count,
        quality = item_stack.quality,
        health = item_stack.health,
    }
end

local function matches_factory(factory, entity)
    return factory and not factory.removing and factory.layout and factory.layout.name == entity.name and factory.force == entity.force
        and factory.inside_surface and factory.inside_surface.valid
end

local function unpack_factory(factory, entity, id, consumed_item)
    factory.quality = factory_quality()
    -- A refused cleanup can leave an intact room without part of its infrastructure.
    ensure_interior(factory)
    create_factory_exterior(factory, entity)
    storage.saved_factories[id] = nil
    if consumed_item and consumed_item == factory.item then
        factory.item = nil -- This item was paid to the engine, not an outstanding hull to refund.
    else
        clear_redundant_packed_item(factory)
    end
end

local function factory_placement_message(entity, key)
    if not entity.valid then return end -- a synchronous blueprint listener may have removed the hull
    factorissimo.create_flying_text {position = entity.position, text = {"factory-connection-text." .. key}}
end

local function handle_factory_placed(entity, tags, packed_stack, platform)
    if not tags or type(tags.id) ~= "number" then
        create_fresh_factory(entity)
        if tags and tags.factorissimo_action == "copy" then factory_placement_message(entity, "copy-source-unavailable") end
        return
    end

    local id = tags.id
    local saved = storage.saved_factories[id]
    local source = storage.factories[id]
    local action = tags.factorissimo_action
    if packed_stack then
        local old_item = packed_stack.item
        if matches_factory(saved, entity) and saved_factory_of_stack(packed_stack) == saved then
            unpack_factory(saved, entity, id, old_item)
            return
        end
        -- A stale duplicate of an already placed/deleted factory is only an empty hull.
        if saved or not ((source and source.built) or (storage.was_deleted and storage.was_deleted[id])) then
            factory_placement_message(entity, "invalid-factory-data")
            local spilled = entity.surface.spill_item_stack {
                position = entity.position, stack = packed_stack,
                allow_belts = false, max_radius = 0, use_start_position_on_failure = true,
            }
            if spilled[1] then
                local returned = spilled[1].valid and spilled[1].stack.item
                if saved and is_packed_item_of(returned, saved) and (saved.item == old_item or not is_packed_item_of(saved.item, saved)) then
                    saved.item = returned
                end
                entity.destroy()
                return
            end
        end
        create_fresh_factory(entity)
        return
    end

    local matches_saved = matches_factory(saved, entity) and not saved.built
    if action == "rebuild" then
        local position = entity.position
        if matches_saved and saved.rebuild_unit and saved.rebuild_unit == tags.factorissimo_ticket
            and saved.outside_surface == entity.surface and saved.outside_x == position.x and saved.outside_y == position.y then
            unpack_factory(saved, entity, id)
            return
        end
        create_fresh_factory(entity)
        factory_placement_message(entity, "recovery-source-unavailable")
        return
    end
    if matches_saved then
        local cut = action == "cut" and saved.cut_ticket and saved.cut_ticket == tags.factorissimo_ticket
        local target = action == "platform" and saved.platform_target
        local position = entity.position
        local on_platform = target and platform and entity.surface.platform == platform
            and target.surface == entity.surface.index and target.x == position.x and target.y == position.y
            and target.ticket == tags.factorissimo_ticket
        if cut or on_platform then
            unpack_factory(saved, entity, id)
            return
        end
    end

    -- A bare legacy blueprint ID is only a plan reference, even if the original is packed.
    local factory = create_fresh_factory(entity)
    if (action == nil or action == "copy" or action == "cut") and matches_factory(source or saved, entity)
        and factorissimo.copy_entity_ghosts(source or saved, factory) then
        factorissimo.update_overlay(factory)
        return
    end
    factory_placement_message(entity, "copy-source-unavailable")
end

-- https://github.com/notnotmelon/factorissimo-2-notnotmelon/issues/259
local function try_randomly_tag_an_itemized_factory_from_space_platform_hub(entity_ghost, player_index)
    if not player_index then return end
    if entity_ghost.tags then return end
    local player = game.get_player(player_index)
    if not player then return end
    local space_platform = entity_ghost.surface.platform
    if not space_platform then return end
    local hub = space_platform.hub
    if not hub then return end
    local cursor_ghost = player.cursor_ghost
    if not cursor_ghost then return end
    local cursor_ghost_name = player.cursor_ghost.name.name
    if not has_layout(cursor_ghost_name) then return end
    if not cursor_ghost_name:ends_with("-instantiated") then return end
    local inventory = hub.get_inventory(defines.inventory.hub_main)
    if not inventory then return end
    if inventory.get_item_count {name = cursor_ghost_name, quality = cursor_ghost.quality.name} == 0 then return end

    local random_indicies = {}
    for i = 1, #inventory do
        local stack = inventory[i]
        if stack and stack.valid_for_read and stack.name == cursor_ghost_name and stack.quality.name == cursor_ghost.quality.name then
            local factory = saved_factory_of_stack(stack)
            if factory and factory.force == entity_ghost.force and factory.layout.name == entity_ghost.ghost_name
                and factory.inside_surface and factory.inside_surface.valid and factory.inside_surface.name == "space-factory-floor" then
                random_indicies[#random_indicies + 1] = i
            end
        end
    end

    if #random_indicies == 0 then return end
    local index = random_indicies[math.random(1, #random_indicies)]
    local tags = inventory[index].tags
    local factory = storage.saved_factories[tags.id]
    local position = entity_ghost.position
    local ticket = entity_ghost.unit_number
    -- Preserve the hub fallback without making an untyped (or copied) blueprint an unpack request.
    factory.platform_target = {surface = entity_ghost.surface.index, x = position.x, y = position.y, ticket = ticket}
    tags.factorissimo_action = "platform"
    tags.factorissimo_ticket = ticket
    entity_ghost.tags = tags

    if #random_indicies > 1 then
        local certainty = string.format("%.2f", 100 / #random_indicies)
        local gps_1 = entity_ghost.gps_tag
        local gps_2 = string.format("[gps=%s,%s,%s]", factory.inside_x, factory.inside_y, factory.inside_surface.name)
        game.print {"command-help-message.could-not-determine-with-certainty", gps_1, gps_2, certainty}
    end
end

local function tags_of_stack(stack)
    if stack and stack.valid_for_read and stack.is_item_with_tags then
        local tags = stack.tags
        if tags and tags.id then return tags end
    end
    return nil
end

factorissimo.on_event(factorissimo.events.on_built(), function(event)
    local entity = event.entity
    if not entity.valid then return end
    local entity_type = entity.type

    if entity_type == BUILDING_TYPE then
        if not has_layout(entity.name) then return end
        -- A real packed item takes precedence over a conflicting ghost.
        local packed_name = entity.name .. "-instantiated"
        local inventory = event.consumed_items
        local stack = event.stack
        if inventory then
            for i = 1, #inventory do
                local consumed = inventory[i]
                if consumed.valid_for_read and consumed.name == packed_name then
                    stack = consumed
                    break
                end
            end
        end
        local packed_tags = stack and stack.valid_for_read and stack.name == packed_name and tags_of_stack(stack)
        handle_factory_placed(entity, packed_tags or event.tags, packed_tags and stack, event.platform)
        return
    end

    if entity_type ~= "entity-ghost" then return end
    local ghost_name = entity.ghost_name
    if not has_layout(ghost_name) then return end

    try_randomly_tag_an_itemized_factory_from_space_platform_hub(entity, event.player_index)

    local tags = entity.tags
    if tags and tags.id then
        if tags.factorissimo_action == "rebuild" and entity.ghost_unit_number ~= tags.factorissimo_ticket then
            tags.factorissimo_action = "copy"
            tags.factorissimo_ticket = nil
            entity.tags = tags
        end
        local copied_from_factory = copy_source(entity, tags)
        if copied_from_factory then factorissimo.update_overlay(copied_from_factory, entity) end
    end
end, factorissimo.join_filters(building_filters, factorissimo.ghost_filters {BUILDING_TYPE}))

-- How to clone your factory
-- This implementation will not actually clone factory buildings, but move them to where they were cloned.
local clone_forbidden_prefixes = {
    "factory-1-",
    "factory-2-",
    "factory-3-",
    "factory-4-",
    "space-factory-1-",
    "space-factory-2-",
    "space-factory-3-",
    "factory-power-input-",
    "factory-connection-indicator-",
    "factory-power-pole",
    "factory-distribution-power-pole",
    "factory-overlay-controller",
    "factory-port-marker",
    "factory-blueprint-anchor",
    "factory-fluid-dummy-connector-",
    "factory-fluid-terminal-",
    "factory-linked-",
    "factory-requester-chest-",
    "factory-eject-chest-",
    "factory-construction-chest",
    "factory-construction-roboport",
    "factory-hidden-construction-robot",
    "factory-hidden-construction-roboport",
    "factory-hidden-radar-",
    "factory-global-electric-network-pole",
    "factory-circuit-connector-invisible",
    "factory-heat-dummy-connector",
    "factory-inside-pump-input",
    "factory-inside-pump-output",
    "factory-outside-pump-input",
    "factory-outside-pump-output",
    "factory-specialization-",
}

local clone_forbidden_cache = {["factory-hidden-radar"] = true}
local function is_entity_clone_forbidden(name)
    local cached = clone_forbidden_cache[name]
    if cached ~= nil then return cached end
    local forbidden = false
    for _, prefix in pairs(clone_forbidden_prefixes) do
        if name:sub(1, #prefix) == prefix then
            forbidden = true
            break
        end
    end
    clone_forbidden_cache[name] = forbidden
    return forbidden
end

factorissimo.on_event(defines.events.on_entity_cloned, function(event)
    local src_entity = event.source
    local dst_entity = event.destination
    if not dst_entity.valid then return end
    local function reject_clone()
        if not dst_entity.destroy() then log("Factorissimo: could not discard clone of " .. dst_entity.name) end
    end
    if is_entity_clone_forbidden(dst_entity.name) then
        reject_clone()
    elseif src_entity.valid and has_layout(src_entity.name) then
        local factory = get_factory_by_building(src_entity)
        if not factory then return end
        -- Cloning is a move, not a transfer of an interior and its stock to a different force.
        if dst_entity.force ~= factory.force or factory.removing or not src_entity.destroy() then
            reject_clone()
            return
        end
        cleanup_factory_exterior(factory)
        create_factory_exterior(factory, dst_entity)
    end
end)

-- MISC --

commands.add_command("give-lost-factory-buildings", {"command-help-message.give-lost-factory-buildings"}, function(event)
    if not event.player_index then
        local message = 'Для возврата фабрик нужен инвентарь подключённого игрока-администратора.'
        localised_print(message)
        rcon.print(message)
        return
    end
    local player = game.get_player(event.player_index)
    if not (player and player.connected and player.admin) then return end
    local inventory = player.get_main_inventory()
    if not inventory then return end

    local held = {}
    local function note(stack)
        local tags = tags_of_stack(stack)
        local factory = tags and storage.saved_factories[tags.id]
        if factory and factory.layout and stack.name == factory.layout.name .. "-instantiated"
            and current_pack(factory, tags) then held[tags.id] = true end
    end
    for i = 1, #inventory do note(inventory[i]) end
    note(player.cursor_stack)

    for id, factory in pairs(storage.saved_factories) do
        local item_name = factory.layout and (factory.layout.name .. "-instantiated")
        if factory.force == player.force and factory.inside_surface and factory.inside_surface.valid
            and not held[id] and not is_packed_item_of(factory.item, factory) and item_name and prototypes.item[item_name] then
            local quality = factory.building_quality
            if quality and not prototypes.quality[quality] then quality = nil end
            local generation = (factory.pack_generation or 0) + 1
            local inserted = player.insert {
                name = item_name,
                count = 1,
                tags = {id = id, factorissimo_pack = generation},
                quality = quality,
                custom_description = generate_factory_item_description(factory),
            }
            if inserted > 0 then
                -- Retire the old tag only after the replacement has been delivered.
                factory.pack_generation = generation
                for i = 1, #inventory do
                    local tags = tags_of_stack(inventory[i])
                    if current_pack(factory, tags) and inventory[i].name == item_name then
                        factory.item = inventory[i].item
                        break
                    end
                end
            end
        end
    end
end)

factorissimo.on_event(defines.events.on_forces_merging, function(event)
    placement_revision = placement_revision + 1
    for _, factory in pairs(storage.factories) do
        if not (factory.force and factory.force.valid) then
            transfer_owner(factory, game.forces["player"])
        end
        if factory.force == event.source then transfer_owner(factory, event.destination) end
    end
end)

-- The destination keeps its own research. Re-evaluate after the engine has reassigned the hulls
-- and helpers, before the travel handler rebuilds the passage index.
factorissimo.on_event(defines.events.on_forces_merged, function()
    if storage.factories then activate_factories(true) end
end)
