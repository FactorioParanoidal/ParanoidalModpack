-- This file contains frankly way too much code to basically make doors work.
-- Warning to future mainainers: do not attempt to rewrite this with landmines. Trust me.

local find_surrounding_factory = remote_api.find_surrounding_factory
local find_factory_by_area = remote_api.find_factory_by_area
local Passages = require("script.passages")
local d = defines.direction
local travel_cooldown = 35

factorissimo.on_event(factorissimo.events.on_init(), function()
    storage.last_player_teleport = storage.last_player_teleport or {}
    Passages.rebuild()
end)
factorissimo.on_event(defines.events.on_forces_merged, Passages.rebuild)
factorissimo.on_event(defines.events.on_player_removed, function(event)
    if storage.last_player_teleport then storage.last_player_teleport[event.player_index] = nil end
    local returns = storage.factory_travel_returns
    if returns then returns[event.player_index] = nil end
end)

--- This function exists in order to teleport the personal robopots of a player along with the player when moving between factories.
local function purgatory_surface()
    if remote.interfaces["RSO"] then -- RSO compatibility
        pcall(remote.call, "RSO", "ignoreSurface", "factory-travel-surface")
    end

    local planet = game.planets["factory-travel-surface"]
    if planet.surface then return planet.surface end

    local surface = planet.create_surface()
    surface.set_chunk_generated_status({0, 0}, defines.chunk_generated_status.entities)
    surface.set_chunk_generated_status({-1, 0}, defines.chunk_generated_status.entities)
    surface.set_chunk_generated_status({0, -1}, defines.chunk_generated_status.entities)
    surface.set_chunk_generated_status({-1, -1}, defines.chunk_generated_status.entities)

    return surface
end

-- Retry only a failed return from the transit surface, even if the player stops walking.
local ExternalRooms = factorissimo.external_rooms
local function same_traveller(player, body, surface)
    return player.valid and player.connected and body and body.valid and player.character == body
        and player.controller_type == defines.controllers.character and not player.driving
        and surface and surface.valid and player.physical_surface == surface and body.surface == surface
end

local function at_position(player, position)
    local p = player.physical_position
    return math.abs(p.x - (position.x or position[1])) <= 1/256 and math.abs(p.y - (position.y or position[2])) <= 1/256
end

local function current_origin(pending)
    local surface = pending.surface
    if not (surface and surface.valid and pending.position) or pending.owner == "external-room" then return false end
    if pending.origin_room_id or storage.surface_factories[surface.index] then
        local room = find_surrounding_factory(surface, pending.position)
        return room and room.id == pending.origin_room_id and not room.removing and storage.factories[room.id] == room
    end
    return true
end

local function return_traveller(player, pending)
    local body = pending.body or player.character -- legacy pending return
    if not same_traveller(player, body, pending.transit) then return false end
    local surface, position = pending.surface
    if current_origin(pending) and (not pending.force or pending.force == player.force) then
        position = surface.find_non_colliding_position(body.name, pending.position, 5, 0.25, false)
    end
    if not position or surface.get_tile(position).name == "out-of-map" then
        surface, position = ExternalRooms.emergency_landing(body, pending.transit.index)
    end
    return position and same_traveller(player, body, pending.transit) and surface.valid
        and player.teleport(position, surface) and same_traveller(player, body, surface)
end

local function recover_travel(player, tick)
    local returns = storage.factory_travel_returns
    local index = player.index
    local pending = returns and returns[index]
    if not pending then return end
    if pending.owner == "external-room" and ExternalRooms.has_visit(index) then
        if tick - (storage.last_player_teleport[player.index] or 0) >= travel_cooldown then
            storage.last_player_teleport[player.index] = tick
            if ExternalRooms.recover_travel(player, pending) then
                if returns[index] == pending then returns[index] = nil end
                if player.valid then factorissimo.update_factory_preview(player) end
            end
        end
    -- Without a matching visit, only the original body may use the emergency landing.
    elseif pending.owner == "external-room" and not pending.body
        or not (pending.transit and pending.transit.valid) or player.physical_surface ~= pending.transit
        or pending.body and (not pending.body.valid or pending.body.surface ~= pending.transit
            or player.character and player.character ~= pending.body) then
        returns[player.index] = nil
    elseif tick - (storage.last_player_teleport[player.index] or 0) >= travel_cooldown then
        storage.last_player_teleport[player.index] = tick
        if return_traveller(player, pending) then
            if returns[index] == pending then returns[index] = nil end
            factorissimo.update_factory_preview(player)
        end
    end
    return true
end

local function teleport_safely(player, surface, position, prechecked, metadata, route_valid)
    if not (player.valid and surface and surface.valid) then return false end
    -- Throttle failed attempts as well as successes, so holding a key cannot spam teleports.
    storage.last_player_teleport[player.index] = game.tick
    if not player.character then -- God controller: no personal robots to transfer.
        if metadata or not player.teleport(position, surface) or not player.valid or player.physical_surface ~= surface
            or not at_position(player, position) then return false end
    else
        local body, origin, origin_surface, force = player.character, player.physical_position, player.physical_surface, player.force
        if not prechecked then
            position = surface.find_non_colliding_position(body.name, position, 5, 0.5, false)
            if not position then return false end
        end
        local source = storage.surface_factories[origin_surface.index] and find_surrounding_factory(origin_surface, origin)
        local origin_room_id = source and source.id
        local transit = purgatory_surface()
        if not same_traveller(player, body, origin_surface) or not at_position(player, origin) or player.force ~= force then return false end
        local waypoint = {0, 0}
        local moved = player.teleport(waypoint, transit)
        -- Instant teleport handlers can change the body, permissions, host or landing.
        local ready = moved and same_traveller(player, body, transit) and at_position(player, waypoint)
            and surface.valid and player.force == force
            and (not route_valid or route_valid())
        if ready and metadata then
            ready = ExternalRooms.transit_ready(player, metadata, transit, surface, position)
        elseif ready then
            local clear = surface.find_non_colliding_position(body.name, position, 0.01, 0.01, false)
            ready = clear and clear.x == position.x and clear.y == position.y and surface.get_tile(clear).name ~= "out-of-map"
        end
        if not (ready and player.teleport(position, surface) and same_traveller(player, body, surface) and at_position(player, position)) then
            if player.valid and transit.valid and player.physical_surface == transit and body.valid and body.surface == transit then
                local pending = {surface = origin_surface, position = origin, transit = transit, body = body, force = force,
                    origin_room_id = origin_room_id, owner = metadata and metadata.owner, operation = metadata and metadata.operation,
                    visit_id = metadata and metadata.visit_id, door_id = metadata and metadata.door_id}
                if metadata or not return_traveller(player, pending) then
                    if not player.valid or player.physical_surface ~= transit then return false end
                    storage.factory_travel_returns = storage.factory_travel_returns or {}
                    storage.factory_travel_returns[player.index] = pending
                    log("Factorissimo: scheduled travel recovery for player " .. player.index)
                    return false, true
                end
            end
            return false
        end
    end
    if player.valid then factorissimo.update_factory_preview(player) end
    return true
end

-- https://mods.factorio.com/mod/jetpack
local function get_jetpacks()
    local jetpack = script.active_mods.jetpack and remote.interfaces.jetpack
    if jetpack and jetpack.get_jetpacks then
        local packs = remote.call("jetpack", "get_jetpacks", {})
        if type(packs) == "table" then return packs end
    end
    return nil
end

-- Check for the mech suit or the jetpack mod
-- I could not find a good way to check if the mech suit jetpack is "active" so just it returns true
-- This is fine as the mech suit is effectively always active
local function is_airborne(jetpacks, player)
    if not player.character then return false end

    local armor_inventory = player.get_inventory(defines.inventory.character_armor)
    if armor_inventory then
        for i = 1, #armor_inventory do
            local armor = armor_inventory[i]
            if armor.valid_for_read and armor.prototype.provides_flight then
                return true
            end
        end
    end

    if not jetpacks then return false end
    local data = jetpacks[player.character.unit_number]
    return type(data) == "table" and data.status == "flying"
end

-- The remote view has no well-defined position; it is handled by shift clicking the factory/power monitor.
-- God, editor and spectator controllers walk in and out like characters (e.g. Blueprint Sandboxes).
local function check_position_and_leave_factory(player, factory, position, is_airborne)
    if not factory then return end

    local y = position.y + (is_airborne and 0.5 or -1)
    if y <= factory.inside_door_y then return end

    if math.abs(position.x - factory.inside_door_x) >= 4 then return end
    if not (factory.outside_surface and factory.outside_surface.valid) then return end

    local destination, x, y = factory.outside_surface, factory.outside_door_x, factory.outside_door_y
    local id, built, hull, owner = factory.id, factory.built, factory.building, factory.force
    local function still_leads_out()
        if not (factory.layout and not factory.removing and storage.factories[id] == factory and factory.built == built
            and factory.force == owner and factory.outside_surface == destination and factory.outside_door_x == x and factory.outside_door_y == y) then return false end
        -- A room already packed when the player reached the door still has a legitimate exit.
        if not built then return storage.saved_factories[id] == factory end
        return hull and hull.valid and factory.building == hull and hull.force == owner and hull.surface == destination
            and hull.position.x == factory.outside_x and hull.position.y == factory.outside_y
    end
    if still_leads_out() and teleport_safely(player, destination, {x, y}, false, nil, still_leads_out) then
        factorissimo.update_overlay(factory)
    end
    return true -- The ordinary doorway owns this attempt, even if travel failed.
end

local function check_position_and_enter_factory(player, surface, position, direction, is_airborne)
    local is_moving_upwards = is_airborne or direction == d.north or direction == d.northeast or direction == d.northwest

    if not is_moving_upwards then return end

    local factory = find_factory_by_area {
        surface = surface,
        area = (not is_airborne) and {
            {position.x - 0.2, position.y - 0.3},
            {position.x + 0.2, position.y}
        } or nil,
        position = is_airborne and position or nil
    }

    if not factory or factory.inactive or not (factory.inside_surface and factory.inside_surface.valid) then return end

    local door_width = is_airborne and 4 or 0.9
    local is_standing_in_doorway = position.y > factory.outside_y + 1 and math.abs(position.x - factory.outside_x) < door_width
    if not is_standing_in_doorway then return end

    local hull, destination, owner, id = factory.building, factory.inside_surface, factory.force, factory.id
    local x, y = factory.inside_door_x, factory.inside_door_y
    local function still_leads_in()
        if not (factory.built and not factory.inactive and not factory.removing and factory.inside_surface == destination
            and factory.force == owner and storage.factories[id] == factory
            and factory.inside_door_x == x and factory.inside_door_y == y
            and hull and hull.valid and factory.building == hull and hull.force == factory.force and hull.surface == surface) then return false end
        local p = hull.position
        return p.x == factory.outside_x and p.y == factory.outside_y
    end
    if still_leads_in() then
        teleport_safely(player, destination, {x, y}, false, nil, still_leads_in)
    end
    return true -- Do not try a passage after a matched ordinary doorway.
end

local function try_passage(player, factory, position, direction)
    local surface, port, dx, dy = Passages.destination(factory, position, direction)
    if not surface then return false end

    -- Cross-surface teleport does not check collisions; accept only the exact tile center.
    local character = player.character.name
    local function clear_tile(candidate)
        local clear = surface.find_non_colliding_position(character, candidate, 0.01, 0.01, true)
        if clear and clear.x == candidate.x and clear.y == candidate.y then return clear end
    end

    -- Find a free cell along the wall before attempting any teleport.
    local arrival = clear_tile(port) or clear_tile({x = port.x - dy, y = port.y + dx})
        or clear_tile({x = port.x + dy, y = port.y - dx})
    if arrival then
        local function still_paired()
            local target, cell = Passages.destination(factory, position, direction)
            return target == surface and cell.x == port.x and cell.y == port.y
        end
        teleport_safely(player, surface, arrival, true, nil, still_paired)
    end
    return true
end

-- Reuse the ordinary door checks; nothing polls passage pairs or their endpoints.
factorissimo.on_nth_tick(6, function(event)
    -- Existing 9.20.0 saves may load the new Lua without a configuration-changed event.
    if not storage.factory_passages or storage.factory_passage_revision ~= Passages.revision then
        Passages.rebuild()
    elseif storage.factory_passage_marker_revision ~= Passages.marker_revision then
        Passages.refresh_saved_markers()
    end
    local tick = event.tick
    local last_teleport = storage.last_player_teleport
    if not last_teleport then return end
    ExternalRooms.maintenance(tick, teleport_safely)
    local jetpacks -- fetched once, only when somebody is walking
    for _, player in pairs(game.connected_players) do
        local controller = player.controller_type
        if not recover_travel(player, tick) and controller ~= defines.controllers.remote and not player.driving
            and tick - (last_teleport[player.index] or 0) >= travel_cooldown then
            local walking_state = player.walking_state
            local walking = walking_state.walking
            local direction = walking and walking_state.direction or nil
            local handled = ExternalRooms.has_visit(player.index)
                and ExternalRooms.process(player, tick, direction, teleport_safely) or false
            if not handled and walking then
                if jetpacks == nil then jetpacks = get_jetpacks() or false end
                local airborne = is_airborne(jetpacks or nil, player)
                local surface, position = player.physical_surface, player.physical_position
                handled = check_position_and_enter_factory(player, surface, position, direction, airborne) or false
                if not handled then
                    local southwards = direction == d.south or direction == d.southeast or direction == d.southwest
                    local can_use_passage = controller == defines.controllers.character and player.character
                    if southwards or can_use_passage then
                        local factory = find_surrounding_factory(surface, position)
                        handled = southwards and check_position_and_leave_factory(player, factory, position, airborne) or false
                        if not handled and can_use_passage then handled = try_passage(player, factory, position, direction) end
                    end
                end
                if not handled then ExternalRooms.process(player, tick, direction, teleport_safely) end
            end
        end
    end
end)
