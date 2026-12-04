local find_surrounding_factory = remote_api.find_surrounding_factory
local Adjacent = require("adjacent")
local adjacent_types = {belt = true, fluid = true, chest = true}
factorissimo.recheck_adjacent_factory_connections = Adjacent.recheck_neighbors

local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max

local type_map = {}
local fluid_terminal_names

-- Not using metatables, for..... reasons
local c_unlocked = {}
local c_color = {}
local c_connect = {}
local c_recheck = {}
local c_direction = {}
local c_rotate = {}
local c_adjust = {}
local c_tick = {}
local c_destroy = {}
local connection_indicator_names = {}
factorissimo.connection_indicator_names = connection_indicator_names
local connectable_entity_types = {}

local function register_connection_type(ctype, class)
    for _, etype in pairs(class.entity_types) do
        type_map[etype] = ctype
        connectable_entity_types[#connectable_entity_types + 1] = etype
    end
    c_unlocked[ctype] = class.unlocked
    c_color[ctype] = class.color
    c_connect[ctype] = class.connect
    c_recheck[ctype] = class.recheck
    c_direction[ctype] = class.direction
    c_rotate[ctype] = class.rotate
    c_adjust[ctype] = class.adjust
    c_tick[ctype] = class.tick
    c_destroy[ctype] = class.destroy
    for _, name in pairs(class.indicator_settings) do
        connection_indicator_names["factory-connection-indicator-" .. ctype .. "-" .. name] = ctype
    end
end

local function is_connectable(entity)
    if not (entity and entity.valid) then return end
    local ctype = type_map[entity.type] or type_map[entity.name]
    if ctype == "fluid" and fluid_terminal_names[entity.name] then return end
    return ctype
end
factorissimo.is_connectable = is_connectable

-- Connection data structure --

local CONNECTION_UPDATE_RATE = 5
local CYCLIC_BUFFER_SIZE = 600
local connection_revision = 2 -- recheck saved chest connections before their first transfer
local refresh_connections = false
factorissimo.on_event(factorissimo.events.on_load(), function()
    refresh_connections = storage.adjacent_connections_version ~= connection_revision
end)
factorissimo.on_event(factorissimo.events.on_init(), function()
    storage.connections = storage.connections or {}
    storage.delayed_connection_checks = storage.delayed_connection_checks or {}
    for i = 0, CYCLIC_BUFFER_SIZE - 1 do
        storage.connections[i] = storage.connections[i] or {}
    end

    -- https://github.com/notnotmelon/factorissimo-2-notnotmelon/issues/206
    for _, factory in pairs(storage.factories) do
        if factory.built then factorissimo.recheck_factory_connections(factory, nil, nil, true) end
    end
    storage.adjacent_connections_version = connection_revision
    refresh_connections = false
end)

--- Delays are kept on the update grid: a connection queued between the slots would never tick again.
local function normalize_delay(delay)
    delay = max(CONNECTION_UPDATE_RATE, ceil(delay / CONNECTION_UPDATE_RATE) * CONNECTION_UPDATE_RATE)
    if delay > CYCLIC_BUFFER_SIZE then delay = CYCLIC_BUFFER_SIZE end
    return delay
end

local function add_connection_to_queue(conn)
    local current_pos = (floor(game.tick / CONNECTION_UPDATE_RATE) + 1) * CONNECTION_UPDATE_RATE % CYCLIC_BUFFER_SIZE
    local slot = storage.connections[current_pos]
    slot[#slot + 1] = conn
end

-- Connection settings --

local function get_connection_settings(factory, cid, ctype)
    factory.connection_settings[cid] = factory.connection_settings[cid] or {}
    factory.connection_settings[cid][ctype] = factory.connection_settings[cid][ctype] or {}
    return factory.connection_settings[cid][ctype]
end
factorissimo.get_connection_settings = get_connection_settings

local function mirror_settings(source, target, ctype)
    if ctype == "fluid" then
        target.input_mode = not source.input_mode
    elseif ctype == "chest" then
        local mode = source.mode or 0
        target.mode = mode == 0 and 0 or 3 - mode
        target.delay = source.delay
    end
end

local function sync_pair_settings(conn, from_factory)
    local other = conn._other_factory
    if not other then return end
    local settings = get_connection_settings(other, conn._other_id, conn._type)
    if from_factory == other then
        mirror_settings(settings, conn._settings, conn._type)
    else
        mirror_settings(conn._settings, settings, conn._type)
    end
end

-- Blueprint tags are expressed from the factory containing the selected indicator.
function factorissimo.connection_settings_changed(factory, cid)
    local conn = factory.connections[cid]
    if conn then sync_pair_settings(conn, factory) end
end

-- Connection indicators --

local function set_connection_indicator(factory, cid, ctype, setting, dir)
    local old_indicator = factory.connection_indicators[cid]
    if old_indicator and old_indicator.valid then old_indicator.destroy() end
    local cpos = factory.layout.connections[cid]
    local new_indicator = factory.inside_surface.create_entity {
        name = "factory-connection-indicator-" .. ctype .. "-" .. setting,
        force = factory.force,
        position = {x = factory.inside_x + cpos.inside_x + cpos.indicator_dx, y = factory.inside_y + cpos.inside_y + cpos.indicator_dy},
        create_build_effect_smoke = false,
        direction = dir,
        quality = factory.quality
    }
    if new_indicator then new_indicator.destructible = false end
    factory.connection_indicators[cid] = new_indicator
end

local function delete_connection_indicator(factory, cid, ctype)
    local old_indicator = factory.connection_indicators[cid]
    if old_indicator and old_indicator.valid then old_indicator.destroy() end
end

-- Connection changes --

local function update_connection_indicators(conn)
    local setting, dir = c_direction[conn._type](conn)
    set_connection_indicator(conn._factory, conn._id, conn._type, setting, dir)
    if conn._other_factory then
        -- Opposite walls have opposite local in/out meanings, but the same world flow direction.
        set_connection_indicator(conn._other_factory, conn._other_id, conn._type, setting, dir)
    end
end

local function register_connection(factory, cid, ctype, conn, settings, other)
    conn._id = cid
    conn._type = ctype
    conn._factory = factory
    conn._settings = settings
    conn._valid = true
    factory.connections[cid] = conn
    if other then
        conn._other_factory = other.factory
        conn._other_id = other.cid
        other.factory.connections[other.cid] = conn
        sync_pair_settings(conn)
    end
    -- A pair is one transport job even though it occupies a port in each factory.
    if conn.do_tick_update then add_connection_to_queue(conn) end
    update_connection_indicators(conn)
end

--- Only call this when factory.connections[cid] == nil!
--- `silent` suppresses the "research required" text during bulk rechecks.
local function init_connection(factory, cid, cpos, silent, neighbor_boxes)
    if not factory.built or factory.inactive or not cpos then return end
    local outside_surface, inside_surface = factory.outside_surface, factory.inside_surface
    if not (outside_surface and outside_surface.valid) then return end
    if not (inside_surface and inside_surface.valid) then return end
    local force = factory.force
    local other = Adjacent.find(factory, cpos, neighbor_boxes)
    if other then
        -- Stable ownership keeps direction and the queue independent of which end triggered a check.
        if factory.id > other.factory.id then
            if not other.factory.connections[other.cid] then
                return init_connection(other.factory, other.cid, other.cpos, silent)
            end
            return
        end
        if other.factory.connections[other.cid] then return end
        outside_surface = other.factory.inside_surface
        if not (outside_surface and outside_surface.valid) then return end
    end

    local outside_position = other and {
        other.factory.inside_x + other.cpos.inside_x, other.factory.inside_y + other.cpos.inside_y
    } or {cpos.outside_x + factory.outside_x, cpos.outside_y + factory.outside_y}
    local outside_entities = outside_surface.find_entities_filtered {
        position = outside_position,
        force = force
    }
    if not outside_entities[1] then return end

    local inside_entities = inside_surface.find_entities_filtered {
        position = {cpos.inside_x + factory.inside_x, cpos.inside_y + factory.inside_y},
        force = force
    }
    if not inside_entities[1] then return end

    local warned = silent
    for _, outside_entity in pairs(outside_entities) do
        local ctype = is_connectable(outside_entity)
        -- Factory exteriors are storage tanks too, but never valid fluid endpoints.
        if ctype and not storage.factories_by_entity[outside_entity.unit_number]
            and (not other or adjacent_types[ctype]) then
            for _, inside_entity in pairs(inside_entities) do
                if is_connectable(inside_entity) == ctype
                    and not storage.factories_by_entity[inside_entity.unit_number] then
                    if not c_unlocked[ctype](force) then
                        -- The connection type is not researched yet: no connection.
                        if not warned then
                            warned = true
                            factorissimo.create_flying_text {position = inside_entity.position, text = {"research-required"}}
                            factorissimo.create_flying_text {position = outside_entity.position, text = {"research-required"}}
                        end
                    else
                        local settings = get_connection_settings(factory, cid, ctype)
                        if other and not next(settings) then
                            local other_settings = get_connection_settings(other.factory, other.cid, ctype)
                            if next(other_settings) then mirror_settings(other_settings, settings, ctype) end
                        end
                        local new_connection = c_connect[ctype](factory, cid, cpos, outside_entity, inside_entity, settings, other)
                        if new_connection then
                            inside_surface.play_sound {path = "entity-close/assembling-machine-3", position = inside_entity.position}
                            outside_surface.play_sound {path = "entity-close/assembling-machine-3", position = outside_entity.position}
                            register_connection(factory, cid, ctype, new_connection, settings, other)
                            return true
                        end
                    end
                end
            end
        end
    end
end
factorissimo.init_connection = init_connection

local function destroy_connection(conn)
    if conn and conn._valid then
        c_destroy[conn._type](conn)
        conn._valid = false
        conn._factory.connections[conn._id] = nil
        delete_connection_indicator(conn._factory, conn._id, conn._type)
        local other = conn._other_factory
        if other then
            other.connections[conn._other_id] = nil
            delete_connection_indicator(other, conn._other_id, conn._type)
            -- The other exterior may be in the middle of being packed/deleted. Recheck after that event.
            local checks = storage.delayed_connection_checks
            checks[#checks + 1] = {factory = conn._factory}
            checks[#checks + 1] = {factory = other}
        end
    end
end
factorissimo.destroy_connection = destroy_connection

local function in_area(x, y, area)
    return x >= area.left_top.x and x <= area.right_bottom.x and y >= area.left_top.y and y <= area.right_bottom.y
end

local function covers_port(entity, surface, x, y, force)
    return entity and entity.valid and entity.surface == surface and entity.force == force
        and in_area(x, y, entity.bounding_box)
end

local function ends_at_ports(conn, neighbor_boxes)
    -- Both port slots refer to the same record; its endpoints are always oriented to its owner.
    local factory = conn._factory
    local cpos = factory.layout.connections[conn._id]
    if not cpos then return false end
    local other = conn._other_factory
    local opos = other and other.layout and other.layout.connections[conn._other_id]
    if other and (not opos or not Adjacent.matches(factory, cpos, other, opos)) then return false end
    if not other and adjacent_types[conn._type] and Adjacent.find(factory, cpos, neighbor_boxes) then return false end
    local outside, inside = conn.outside or conn.outside_entity, conn.inside or conn.inside_entity
    if conn._type == "belt" then
        local input = conn.facing == cpos.direction_in
        outside, inside = input and conn.from or conn.to, input and conn.to or conn.from
    end
    local outside_surface = other and other.inside_surface or factory.outside_surface
    local outside_x = other and other.inside_x + opos.inside_x or factory.outside_x + cpos.outside_x
    local outside_y = other and other.inside_y + opos.inside_y or factory.outside_y + cpos.outside_y
    return covers_port(outside, outside_surface, outside_x, outside_y, factory.force)
        and covers_port(inside, factory.inside_surface, factory.inside_x + cpos.inside_x, factory.inside_y + cpos.inside_y, factory.force)
end

-- Derived from the actual saved layout, not its tier: older and custom layouts may have extra ports.
local port_layouts = setmetatable({}, {__mode = "k"})
function factorissimo.clear_connection_layout_cache()
    port_layouts = setmetatable({}, {__mode = "k"})
end

local function extend_bounds(bounds, x, y)
    if not bounds then return {min_x = x, min_y = y, max_x = x, max_y = y} end
    bounds.min_x, bounds.min_y = min(bounds.min_x, x), min(bounds.min_y, y)
    bounds.max_x, bounds.max_y = max(bounds.max_x, x), max(bounds.max_y, y)
    return bounds
end

local function port_layout(ports)
    local index = port_layouts[ports]
    if index then return index end
    index = {walls = {}, count = 0}
    for cid, cpos in pairs(ports) do
        local wall = index.walls[cpos.direction_out]
        if not wall then
            wall = {}
            index.walls[cpos.direction_out] = wall
        end
        wall[#wall + 1] = cid
        wall.inside = extend_bounds(wall.inside, cpos.inside_x, cpos.inside_y)
        wall.outside = extend_bounds(wall.outside, cpos.outside_x, cpos.outside_y)
        index.outside = extend_bounds(index.outside, cpos.outside_x, cpos.outside_y)
        index.count = index.count + 1
    end
    port_layouts[ports] = index
    return index
end

local function overlaps(bounds, x, y, area)
    return bounds.min_x + x <= area.right_bottom.x and bounds.max_x + x >= area.left_top.x
        and bounds.min_y + y <= area.right_bottom.y and bounds.max_y + y >= area.left_top.y
end

local function recheck_port(factory, cid, cpos, outside_area, inside_area, silent, neighbor_boxes)
    if outside_area and not in_area(cpos.outside_x + factory.outside_x, cpos.outside_y + factory.outside_y, outside_area) then return end
    if inside_area and not in_area(cpos.inside_x + factory.inside_x, cpos.inside_y + factory.inside_y, inside_area) then return end
    local conn = factory.connections[cid]
    if conn then
        if ends_at_ports(conn, neighbor_boxes) then
            local connected, keep = c_recheck[conn._type](conn)
            if connected or keep then return end -- A refused link repair is not permission to clear its buffers.
        end
        destroy_connection(conn)
        init_connection(factory, cid, cpos, silent, neighbor_boxes)
        return true
    end
    return init_connection(factory, cid, cpos, silent, neighbor_boxes)
end

local function recheck_factory_connections(factory, outside_area, inside_area, silent) -- Areas are optional
    if not factory.built then return end
    local ports = factory.layout.connections
    local index = port_layout(ports)
    local wall, neighbor_boxes
    if outside_area or inside_area then
        for _, candidate in pairs(index.walls) do
            if (not outside_area or overlaps(candidate.outside, factory.outside_x, factory.outside_y, outside_area))
                and (not inside_area or overlaps(candidate.inside, factory.inside_x, factory.inside_y, inside_area)) then
                if wall then
                    -- More than one wall: keep the original order of checks across walls.
                    wall = false
                    break
                end
                wall = candidate
            end
        end
        if wall == nil then return end
    elseif index.count > 1 then
        neighbor_boxes = Adjacent.neighbor_boxes(factory, index.outside)
    end

    local changed
    if wall then
        for _, cid in ipairs(wall) do
            if recheck_port(factory, cid, ports[cid], outside_area, inside_area, silent) then changed = true end
        end
    else
        for cid, cpos in pairs(ports) do
            if recheck_port(factory, cid, cpos, outside_area, inside_area, silent, neighbor_boxes) then changed = true end
        end
    end
    return changed
end
factorissimo.recheck_factory_connections = recheck_factory_connections

factorissimo.on_event({defines.events.on_research_finished, defines.events.on_research_reversed}, function(event)
    if not storage.factories then return end -- In case any mod or scenario script calls LuaForce.research_all_technologies() during its on_init
    local research = event.research
    if research.name:find("factory%-connection%-type%-") then
        local force_index = research.force.index
        for _, factory in pairs(storage.factories) do
            local force = factory.force
            if factory.built and force and force.valid and force.index == force_index then
                recheck_factory_connections(factory, nil, nil, true)
            end
        end
    end
end)

-- During deconstruction events of an entity that is part of a connection, the entity is still valid and built, so recheck_factory_connections would not destroy the connection involved.
-- Delaying the recheck causes these connections to be properly deconstructed immediately, instead of having to wait until the connection ticks again.
local function recheck_factory_connections_delayed(factory, outside_area, inside_area)
    local checks = storage.delayed_connection_checks
    checks[#checks + 1] = {
        factory = factory,
        outside_area = outside_area,
        inside_area = inside_area
    }
end

function factorissimo.disconnect_factory_connections(factory)
    for cid, conn in pairs(factory.connections or {}) do
        destroy_connection(conn)
    end
end

-- When a connection piece is placed or destroyed, check if can be connected to a factory building
local function recheck_nearby_connections(entity, delayed, old_position, old_surface)
    if not (entity and entity.valid) then return end
    local surface = old_surface or entity.surface
    if not (surface and surface.valid) then return end
    -- The entity's bounding box already respects its direction; expand it to whole tiles,
    -- plus a margin that reaches the factory buildings (their collision box ends 0.2 tiles inside the tile).
    local box, position = entity.bounding_box, entity.position
    local left_top, right_bottom = box.left_top, box.right_bottom
    if old_position then
        -- A move can rotate a rectangle too; the enclosing square covers both orientations at the old place.
        local radius = max(position.x - left_top.x, right_bottom.x - position.x,
            position.y - left_top.y, right_bottom.y - position.y)
        left_top = {x = old_position.x - radius, y = old_position.y - radius}
        right_bottom = {x = old_position.x + radius, y = old_position.y + radius}
    end
    local area = {
        left_top = {x = floor(left_top.x) - 0.3, y = floor(left_top.y) - 0.3},
        right_bottom = {x = ceil(right_bottom.x) + 0.3, y = ceil(right_bottom.y) + 0.3}
    }

    -- A packed interior can still exist without a bound hull. Skip only the exterior search.
    if storage.factories_by_entity and next(storage.factories_by_entity) then
        local nearby = surface.find_entities_filtered {area = area, type = BUILDING_TYPE}
        for _, building in pairs(nearby) do
            -- Rechecking a port can destroy a passive terminal in this same storage-tank snapshot.
            local factory = Adjacent.factory_from_hull(building)
            if factory and factory.built then
                if delayed then
                    recheck_factory_connections_delayed(factory, area, nil)
                else
                    recheck_factory_connections(factory, area, nil)
                end
            end
        end
    end

    local factory = surface.valid and find_surrounding_factory(surface, old_position or position)
    if factory then
        if delayed then
            recheck_factory_connections_delayed(factory, nil, area)
        else
            recheck_factory_connections(factory, nil, area)
        end
    end
end

function factorissimo.connection_entity_moved(entity, old_position, old_surface)
    if not is_connectable(entity) then return end
    recheck_nearby_connections(entity, false, old_position, old_surface)
    recheck_nearby_connections(entity)
end

-- Entity types (and the circuit connector name) handled by connections, for event filters.
local function connection_entity_filters()
    return factorissimo.entity_filters(connectable_entity_types)
end

local function same_area(a, b)
    return a == b or (a and b and a.left_top.x == b.left_top.x and a.left_top.y == b.left_top.y
        and a.right_bottom.x == b.right_bottom.x and a.right_bottom.y == b.right_bottom.y)
end

-- Connection effects --

factorissimo.on_nth_tick(CONNECTION_UPDATE_RATE, function(event)
    if refresh_connections then
        refresh_connections = false
        for _, factory in pairs(storage.factories) do
            if factory.built then recheck_factory_connections(factory, nil, nil, true) end
        end
        storage.adjacent_connections_version = connection_revision
    end
    -- First let's run all them delayed connection checks
    local checks = storage.delayed_connection_checks
    if checks[1] then
        storage.delayed_connection_checks = {}
        local previous, changed
        for _, check in pairs(checks) do
            -- Only consecutive equal area checks with no intervening topology change are redundant.
            if changed or not previous or previous.factory ~= check.factory
                or not (check.outside_area or check.inside_area)
                or not same_area(previous.outside_area, check.outside_area)
                or not same_area(previous.inside_area, check.inside_area) then
                changed = recheck_factory_connections(check.factory, check.outside_area, check.inside_area)
            end
            previous = check
        end
    end

    local current_pos = event.tick % CYCLIC_BUFFER_SIZE
    local connections = storage.connections
    local current_slot = connections[current_pos]
    if not current_slot[1] then return end
    connections[current_pos] = {}
    for i = 1, #current_slot do
        local conn = current_slot[i]
        local delay = conn._valid and c_tick[conn._type](conn)
        if delay then
            -- Reinsert connection after delay
            local queue_pos = (current_pos + normalize_delay(delay)) % CYCLIC_BUFFER_SIZE
            local new_slot = connections[queue_pos]
            new_slot[#new_slot + 1] = conn
        elseif conn._valid then
            local factory = conn._factory
            destroy_connection(conn)
            if factory.layout then
                init_connection(factory, conn._id, factory.layout.connections[conn._id])
            end
        end
    end
end)

local function find_connection_of_indicator(factory, indicator)
    local unit_number = indicator.unit_number
    for cid, ind2 in pairs(factory.connection_indicators) do
        if ind2 and ind2.valid and ind2.unit_number == unit_number then
            return factory.connections[cid], cid
        end
    end
end

local function rotate(factory, indicator)
    local conn, cid = find_connection_of_indicator(factory, indicator)
    if not conn then return end
    local text, noop = c_rotate[conn._type](conn, factory == conn._other_factory)
    factorissimo.create_flying_text {position = indicator.position, color = c_color[conn._type], text = text}
    if noop then return end
    sync_pair_settings(conn)
    update_connection_indicators(conn)
end

local function adjust(factory, indicator, positive)
    local conn, cid = find_connection_of_indicator(factory, indicator)
    if not conn then return end
    local text, noop = c_adjust[conn._type](conn, positive)
    factorissimo.create_flying_text {position = indicator.position, color = c_color[conn._type], text = text}
    if noop then return end
    sync_pair_settings(conn)
    update_connection_indicators(conn)
end

local function selected_indicator(event)
    local player = game.get_player(event.player_index)
    local entity = player and player.selected
    if not entity or not connection_indicator_names[entity.name] then return nil end
    local factory = find_surrounding_factory(entity.surface, entity.position)
    if not factory then return nil end
    return entity, factory
end

factorissimo.on_event("factory-rotate", function(event)
    local indicator, factory = selected_indicator(event)
    if indicator then rotate(factory, indicator) end
end)

factorissimo.on_event("factory-increase", function(event)
    local indicator, factory = selected_indicator(event)
    if indicator then adjust(factory, indicator, true) end
end)

factorissimo.on_event("factory-decrease", function(event)
    local indicator, factory = selected_indicator(event)
    if indicator then adjust(factory, indicator, false) end
end)

function factorissimo.connection_direction_not_adjustable()
    return {"factory-connection-text.direction-not-adjustable"}, true
end

function factorissimo.connection_rate_not_adjustable()
    return {"factory-connection-text.rate-not-adjustable"}, true
end

register_connection_type("belt", require("belt"))
register_connection_type("chest", require("chest"))
local Fluid = require("fluid")
fluid_terminal_names = Fluid.terminal_names
register_connection_type("fluid", Fluid)

local function fluid_indicator_matches(factory, cid, direction)
    local indicator = factory.connection_indicators[cid]
    return indicator and indicator.valid and indicator.direction == direction
end

-- Prefer reconfiguring a live port to disconnecting it (which would lose its buffers and legacy mode).
function factorissimo.apply_fluid_blueprint(from_factory, conn, input_mode)
    local factory, other = conn._factory, conn._other_factory
    if conn._type ~= "fluid" or not conn._valid or not factory.built or factory.inactive
        or not ends_at_ports(conn) then return false end
    if from_factory == other then input_mode = not input_mode end
    if Fluid.set_direction(conn, input_mode) then
        sync_pair_settings(conn)
        local _, dir = Fluid.direction(conn)
        if not fluid_indicator_matches(factory, conn._id, dir)
            or (other and not fluid_indicator_matches(other, conn._other_id, dir)) then
            update_connection_indicators(conn)
        end
    end
    return true -- On a failed replacement the old port and its settings stay intact.
end
register_connection_type("circuit", require("circuit"))
register_connection_type("heat", require("heat"))

local connection_filters = connection_entity_filters()

factorissimo.on_event(defines.events.script_raised_teleported, function(event)
    factorissimo.connection_entity_moved(event.entity, event.old_position, game.get_surface(event.old_surface_index))
end, connection_filters)

factorissimo.on_event(factorissimo.events.on_destroyed(), function(event)
    local entity = event.entity
    if is_connectable(entity) then
        recheck_nearby_connections(entity, true) -- Delay
    end
end, connection_filters)

factorissimo.on_event(factorissimo.events.on_built(), function(event)
    local entity = event.entity
    if not is_connectable(entity) then return end

    if entity.name == "factory-circuit-connector" then
        entity.operable = false
    end

    recheck_nearby_connections(entity)
end, connection_filters)

factorissimo.on_event(defines.events.on_player_flipped_entity, function(event)
    local entity = event.entity
    if not (entity and entity.valid and connection_indicator_names[entity.name]) then return end
    entity.mirroring = false
    local factory = find_surrounding_factory(entity.surface, entity.position)
    if factory then rotate(factory, entity) end
end)

factorissimo.on_event(defines.events.on_player_rotated_entity, function(event)
    local entity = event.entity
    if not (entity and entity.valid) then return end
    if connection_indicator_names[entity.name] then
        entity.direction = event.previous_direction
    elseif is_connectable(entity) then
        recheck_nearby_connections(entity)
        if entity.valid and entity.type == "underground-belt" then
            local neighbour = entity.underground_belt_neighbour -- Factorio 2.1: LuaEntity::neighbours was removed
            if neighbour then
                recheck_nearby_connections(neighbour)
            end
        end
    end
end)
