local const = require("scripts/constants")
local utils = require("scripts/utils")
local highlight_entity = require("scripts/highlight")
local budget = require("scripts/budget")
local get_belt_type = utils.get_belt_type
local connectables = const.connectables
local lane_cycle = const.lane_cycle
local side_cycle = const.side_cycle
local e = defines.events

-- Paranoidal loaders are selected through presentation shells. Resolve only UI/event
-- entry points; the traversal already receives native belt-connectable entities.
local function resolve_selected(entity)
    if not (entity and entity.valid) then return end
    if entity.type == "constant-combinator" then
        local interface = remote.interfaces.paranoidal_loaders
        if interface and interface.resolve then
            local native = remote.call("paranoidal_loaders", "resolve", entity)
            if native and native.valid then return native end
            if not entity.valid then return end
        end
    end
    return entity
end

-- A modification near a highlight refreshes it after REFRESH_DELAY ticks of quiet,
-- but never later than REFRESH_MAX_DELAY ticks after the first modification
local REFRESH_DELAY = 60
local REFRESH_MAX_DELAY = 300

local connectable_types = {}
for belt_type in pairs(connectables) do
    connectable_types[#connectable_types + 1] = belt_type
end

---@type integer?
local highlight_maximum -- cached runtime-global setting, read lazily

local function get_highlight_maximum()
    if not highlight_maximum then
        highlight_maximum = settings.global["bv-highlight-maximum"].value --[[@as integer]]
    end
    return highlight_maximum
end

local function setup_globals()
    storage.data = {}
    storage.in_progress = {}
    storage.refresh = {}
    storage.pending_loaders = nil
    storage.belt_lines = {}
    storage.clear = {}
    storage.bv_last_slice = nil
    storage.hover = storage.hover or {}
end

---------------------------------------------------------------------------------------------------
-- on_tick is registered only while there is work to do

local on_tick
local tick_registered = false

local function has_work()
    return storage.pending_loaders ~= nil
        or next(storage.in_progress or {}) ~= nil
        or next(storage.clear or {}) ~= nil
        or next(storage.refresh or {}) ~= nil
end

local function set_tick_handler(active)
    if active == tick_registered then return end
    tick_registered = active
    script.on_event(e.on_tick, active and on_tick or nil)
end

local function activate()
    set_tick_handler(true)
end

local function update_tick_handler()
    set_tick_handler(has_work())
end

---------------------------------------------------------------------------------------------------
-- Belt line caching (the straight part of the belt around the origin without merges)

---@return LuaEntity?
local function step_belt(belt, belt_type, belt_neighbours, forward)
    if belt_type == "underground-belt" then
        -- Factorio 2.1: LuaEntity::neighbours was removed (underground_belt_neighbour works on ghosts too)
        if (belt.belt_to_ground_type == "input") == forward then return belt.underground_belt_neighbour end
    elseif belt_type == "linked-belt" then
        if (belt.linked_belt_type == "input") == forward then return belt.linked_belt_neighbour end
    elseif belt_type ~= "transport-belt" then
        return nil
    end
    local list = forward and belt_neighbours.outputs or belt_neighbours.inputs
    return list[1]
end

---@return LuaEntity?
local function next_belt(entity, belt_type)
    if belt_type ~= "transport-belt" and belt_type ~= "underground-belt" and belt_type ~= "linked-belt" then return end
    return step_belt(entity, belt_type, entity.belt_neighbours, true)
end

local function walk_belt(belt, forward, belt_line, max_steps, data, include)
    for _ = 1, max_steps do
        if not utils.can_visit(data, belt) then return end
        local unit_number = belt.unit_number --[[@as number]]
        -- already visited: closed loop or the other walk got here first
        if belt_line[unit_number] then return end
        local belt_type = get_belt_type(belt)
        if belt_type ~= "transport-belt" and belt_type ~= "underground-belt" and belt_type ~= "linked-belt" then return end
        local belt_neighbours = belt.belt_neighbours
        local limit = 1
        if (belt_type == "underground-belt" and belt.belt_to_ground_type == "output")
        or (belt_type == "linked-belt" and belt.linked_belt_type == "output") then
            limit = 0
        end
        if #belt_neighbours.inputs > limit then
            if include then belt_line[unit_number] = true end
            return
        end
        belt_line[unit_number] = true
        belt = step_belt(belt, belt_type, belt_neighbours, forward)
    end
    return belt
end

local function cache_belt_line(data, max_steps)
    local belt_line = data.belt_line
    if data.head then
        data.head = walk_belt(data.head, true, belt_line, max_steps, data)
    end
    if data.tail then
        data.tail = walk_belt(data.tail, false, belt_line, max_steps, data, true)
    end
end

---------------------------------------------------------------------------------------------------
-- Highlight lifecycle

local function release_traversal(data)
    data.refresh_units = nil
    data.head, data.tail, data.next_entities = nil, nil, nil
    data.drawn_offsets, data.drawn_arcs, data.drawn_shapes = nil, nil, nil
    data.passthrough = nil
end

local function clear(index)
    storage.in_progress[index] = nil
    storage.refresh[index] = nil
    local data = storage.data[index]
    if not data then return end
    release_traversal(data)
    data.checked = nil
    data.belt_line = nil
    data.refresh_deadline = nil
    data.has_loaders, data.containers, data.surfaces = nil, nil, nil
    local render = data.render
    if render and next(render) then
        storage.clear[render] = true
        activate()
    end
    data.render = nil
    data.render_n = nil
end

-- Frees traversal-only state once the whole network has been drawn
local function finish(data)
    storage.in_progress[data.index] = nil
    -- Once drawing is complete, refresh only needs membership. Older jobs
    -- have no parallel set and must keep their original, complete index.
    if data.refresh_units then data.checked = data.refresh_units end
    release_traversal(data)
end

---@param data table
---@param entity LuaEntity
---@param belt_type string
local function start(data, entity, belt_type)
    local index = data.index
    local unit_number = entity.unit_number --[[@as number]]
    if not unit_number then return end
    data.force_index = entity.force_index
    data.surfaces = {[entity.surface_index] = true}
    data.has_loaders = false
    local lanes = lane_cycle[data.cycle]
    local sides = belt_type == "splitter" and side_cycle.both or nil
    data.checked = {[unit_number] = utils.empty_check(belt_type)}
    -- Collect alongside traversal rather than sweeping the network on its last tick.
    data.refresh_units = {[unit_number] = true}
    data.next_entities = {}
    for path = 1, 2 do
        data.next_entities[path] = {entity = entity, lanes = lanes, path = path}
        for lane in pairs(lanes) do
            utils.check_entity(data, unit_number, lane, path, sides)
        end
    end
    data.next_index = 1
    data.next_len = 2
    data.drawn_offsets = {}
    data.drawn_arcs = {}
    data.drawn_shapes = {}
    data.passthrough = {{}, {}}
    data.belt_line = {}
    data.head = next_belt(entity, belt_type)
    data.tail = entity
    data.render = {}
    data.render_n = 0
    data.players = {index}
    local player = game.get_player(index)
    data.container_passthrough = player and settings.get_player_settings(player)["bv-container-passthrough"].value
    storage.in_progress[index] = true
    activate()
end

local function refresh(data)
    clear(data.index)
    local entity = data.origin
    local player = game.get_player(data.index)
    if not (player and player.connected and entity and entity.valid and entity.unit_number) then
        data.origin, data.cycle = nil, nil
        return
    end
    local belt_type = get_belt_type(entity)
    if not connectables[belt_type] then return end
    if belt_type ~= entity.type and not data.ghost then return end
    if not lane_cycle[data.cycle] then return end -- the highlight was switched off by the cycle
    start(data, entity, belt_type)
end

script.on_init(function()
    setup_globals()
end)

script.on_load(function()
    update_tick_handler()
end)

script.on_configuration_changed(function(data)
    rendering.clear("belt-visualizer")
    setup_globals()
    update_tick_handler()
end)

script.on_event(e.on_runtime_mod_setting_changed, function(event)
    if event.setting == "bv-highlight-maximum" then
        highlight_maximum = nil
    elseif event.setting == "bv-container-passthrough" then
        for index, data in pairs(storage.data) do
            if (not event.player_index or index == event.player_index) and data.checked then refresh(data) end
        end
    end
end)

local function remove_player(event)
    local index = event.player_index
    clear(index)
    storage.data[index] = nil
    storage.belt_lines[index] = nil
    storage.hover[index] = nil
end

-- The shortcut toggle state survives leaving the game, so the hover state is kept too
script.on_event({e.on_player_left_game, e.on_player_changed_force}, function(event)
    clear(event.player_index)
    storage.data[event.player_index] = nil
end)
script.on_event(e.on_player_removed, remove_player)

-- cycle_lanes: a key press on the same belt steps through both lanes -> left -> right -> off;
-- hovering (cycle_lanes = nil) always starts from both lanes.
local function highlight(event, cycle_lanes)
    local index = event.player_index
    clear(index)
    local player = game.get_player(index) --[[@as LuaPlayer]]
    local selected = player and resolve_selected(player.selected)
    if not (selected and selected.unit_number) then return end
    local ghost = event.input_name ~= "bv-highlight-belt"
    local type = selected.type
    if type == "entity-ghost" then
        if ghost then
            type = selected.ghost_type
        else return end
    end
    if not connectables[type] then return end
    local data = storage.data[index] or {}
    storage.data[index] = data
    local unit_number = selected.unit_number --[[@as number]]
    local filter, filter_quality = utils.get_cursor_item(player)
    local repeat_origin = data.origin and data.origin.valid and data.origin.unit_number == unit_number
    if cycle_lanes and data.ghost == ghost and data.filter == filter and data.filter_quality == filter_quality and repeat_origin and data.cycle then
        -- one step past the lane modes is "off"
        data.cycle = data.cycle % (#lane_cycle + 1) + 1
    else
        data.cycle = 1
    end
    data.index = index
    data.ghost = ghost
    data.filter, data.filter_quality = filter, filter_quality
    data.origin = selected
    if not lane_cycle[data.cycle] then return end -- off: the highlight is already cleared
    start(data, selected, type)
end

-- Paranoidal: the key cycles the lanes in hover mode too instead of freezing the highlight.
-- "disabled" (the old frozen hover state kept in storage) goes back to hover mode.
local function keybind(event)
    if event.in_gui then return end
    local index = event.player_index
    if storage.hover[index] == "disabled" then
        storage.hover[index] = "on"
    end
    highlight(event, true)
end

script.on_event("bv-highlight-belt", keybind)
script.on_event("bv-highlight-ghost", keybind)

script.on_event(e.on_selected_entity_changed, function(event)
    local index = event.player_index
    local data = storage.data[index]
    local hover = storage.hover[index] == "on"
    local belt_line = data and data.belt_line
    if not (hover or belt_line) then return end
    local player = game.get_player(index) --[[@as LuaPlayer]]
    local selected = resolve_selected(player.selected)
    if selected and belt_line and utils.can_visit(data, selected) and belt_line[selected.unit_number] and connectables[get_belt_type(selected)] then
        local name, quality = utils.get_cursor_item(player)
        if data.filter == name and data.filter_quality == quality then
            data.origin = selected
            return
        end
    end
    if not hover then return end
    highlight(event)
end)

script.on_event(e.on_player_cursor_stack_changed, function(event)
    local index = event.player_index
    if storage.hover[index] ~= "on" then return end
    local data = storage.data[index]
    local player = game.get_player(index)
    if not (player and data and data.checked) then return end
    local name, quality = utils.get_cursor_item(player)
    if name == data.filter and quality == data.filter_quality then return end
    data.filter, data.filter_quality = name, quality
    refresh(data)
end)

script.on_event({e.on_player_changed_surface, e.on_player_joined_game}, function(event)
    if storage.hover[event.player_index] == "on" then highlight(event) end
end)

local function toggle_hover(event)
    if event.in_gui then return end
    local index = event.player_index
    local player = game.get_player(index) --[[@as LuaPlayer]]
    local toggle = not player.is_shortcut_toggled("bv-toggle-hover")
    storage.hover[index] = toggle and "on" or "off"
    player.set_shortcut_toggled("bv-toggle-hover", toggle)
    if toggle then highlight(event) else clear(index) end
end

script.on_event("bv-toggle-hover", toggle_hover)
script.on_event(e.on_lua_shortcut, function(event)
    if event.prototype_name ~= "bv-toggle-hover" then return end
    toggle_hover(event)
end)

---------------------------------------------------------------------------------------------------
-- Refreshing after the belt network changes

local function schedule_refresh(data, tick)
    local index = data.index
    local deadline = data.refresh_deadline
    if not (deadline and storage.refresh[index]) then
        deadline = tick + REFRESH_MAX_DELAY
        data.refresh_deadline = deadline
    end
    storage.refresh[index] = math.min(tick + REFRESH_DELAY, deadline)
    activate()
end

local function highlightable(data, entity)
    local checked = data.checked
    if not checked then return false end
    if entity.type == "entity-ghost" and not data.ghost then return false end
    if checked[entity.unit_number] then return true end
    if not utils.can_visit(data, entity) then return false end
    local kind = get_belt_type(entity)
    if not connectables[kind] then return false end
    if data.containers and entity.type ~= "entity-ghost" and (kind == "loader" or kind == "loader-1x1") then
        local box = entity.loader_container
        if box and box.valid and data.containers[box.unit_number] then return true end
    end
    local belt_neighbours = entity.belt_neighbours
    for _, input in pairs(belt_neighbours.inputs) do
        if checked[input.unit_number] then return true end
    end
    for _, output in pairs(belt_neighbours.outputs) do
        if checked[output.unit_number] then return true end
    end
    if kind == "underground-belt" then
        local neighbour = entity.underground_belt_neighbour -- Factorio 2.1: LuaEntity::neighbours was removed
        if neighbour and checked[neighbour.unit_number] then return true end
    elseif kind == "linked-belt" then
        local neighbour = entity.linked_belt_neighbour
        if neighbour and checked[neighbour.unit_number] then return true end
    end
    return false
end

local containers = const.containers
local function entity_modified(entity, tick)
    if not (entity and entity.valid) then return end
    local container = containers[entity.type]
    local loaders
    for _, data in pairs(storage.data) do
        if not container then
            if highlightable(data, entity) then schedule_refresh(data, tick) end
        elseif data.checked and data.container_passthrough and data.has_loaders ~= false and utils.can_visit(data, entity) then
            if data.containers and data.containers[entity.unit_number] then
                schedule_refresh(data, tick)
            else
                -- A newly built chest has no previous membership. Search the
                -- occupied area only once, and only if a loader route is active.
                if not loaders then loaders = utils.find_loaders(entity) end
                for _, loader in pairs(loaders) do
                    if data.checked[loader.unit_number] then schedule_refresh(data, tick); break end
                end
            end
        end
    end
end

local function on_entity_modified(event)
    entity_modified(event.entity or event.destination or event.ghost, event.tick)
end

local filter = {{filter = "transport-belt-connectable"}}
for kind in pairs(containers) do filter[#filter + 1] = {filter = "type", type = kind} end
for _, belt_type in pairs(connectable_types) do
    filter[#filter + 1] = {filter = "ghost_type", type = belt_type}
end

script.on_event(e.on_built_entity, on_entity_modified, filter)
script.on_event(e.on_robot_built_entity, on_entity_modified, filter)
script.on_event(e.on_entity_cloned, on_entity_modified, filter)
script.on_event(e.script_raised_built, on_entity_modified, filter)
script.on_event(e.script_raised_revive, on_entity_modified, filter)
script.on_event(e.on_player_mined_entity, on_entity_modified, filter)
script.on_event(e.on_robot_mined_entity, on_entity_modified, filter)
script.on_event(e.script_raised_destroy, on_entity_modified, filter)
script.on_event(e.on_entity_died, on_entity_modified, filter)
script.on_event(e.on_pre_ghost_deconstructed, on_entity_modified, filter)
script.on_event(e.on_space_platform_built_entity, on_entity_modified, filter)
script.on_event(e.on_space_platform_mined_entity, on_entity_modified, filter)
script.on_event(e.script_raised_teleported, on_entity_modified, filter)

script.on_event(e.on_gui_closed, function(event)
    if event.gui_type ~= defines.gui_type.entity then return end
    local entity = resolve_selected(event.entity)
    local kind = entity and get_belt_type(entity)
    if kind == "splitter" or kind == "lane-splitter" then entity_modified(entity, event.tick) end
end)

script.on_event({e.on_surface_deleted, e.on_surface_cleared}, function(event)
    for _, data in pairs(storage.data) do
        if data.checked and (not data.surfaces or data.surfaces[event.surface_index]) then refresh(data) end
    end
end)
script.on_event(e.on_forces_merged, function(event)
    for _, data in pairs(storage.data) do
        if data.checked and (not data.force_index or data.force_index == event.source_index
            or data.force_index == event.destination.index) then refresh(data) end
    end
end)

-- Splitter filter/priority pasted from another splitter
script.on_event(e.on_entity_settings_pasted, function(event)
    local entity = resolve_selected(event.destination)
    if not (entity and entity.valid and connectables[get_belt_type(entity)]) then return end
    entity_modified(entity, event.tick)
end)

-- After a rotation or flip the former neighbours are no longer linked to the entity,
-- so the highlighted belts around it have to be looked up by area
local function on_entity_reoriented(event)
    local entity = resolve_selected(event.entity)
    local belt_type = entity and entity.valid and get_belt_type(entity)
    if not connectables[belt_type] then return end
    local neighbour
    if belt_type == "underground-belt" then
        neighbour = entity.underground_belt_neighbour -- Factorio 2.1: LuaEntity::neighbours was removed
    elseif belt_type == "linked-belt" then
        neighbour = entity.linked_belt_neighbour
    end
    -- The shell's owner can rotate the native worker later in this same event.
    -- Keep the old-neighbour check below and recheck the actual connection next tick.
    if entity ~= event.entity and next(storage.data) then
        local pending = storage.pending_loaders or {}
        pending[entity.unit_number] = {entity = entity, tick = event.tick}
        storage.pending_loaders = pending
        activate()
    end
    local is_ghost = entity.type == "entity-ghost"
    local nearby
    for _, data in pairs(storage.data) do
        local checked = data.checked
        if checked and (data.ghost or not is_ghost) then
            local hit = highlightable(data, entity) or (neighbour and neighbour.valid and highlightable(data, neighbour))
            if not hit then
                if not nearby then
                    local box = entity.bounding_box
                    local area = {
                        {box.left_top.x - 1, box.left_top.y - 1},
                        {box.right_bottom.x + 1, box.right_bottom.y + 1},
                    }
                    local surface = entity.surface
                    nearby = surface.find_entities_filtered{area = area, type = connectable_types}
                    for _, ghost in pairs(surface.find_entities_filtered{area = area, ghost_type = connectable_types}) do
                        nearby[#nearby + 1] = ghost
                    end
                end
                for _, other in pairs(nearby) do
                    if checked[other.unit_number] then
                        hit = true
                        break
                    end
                end
            end
            if hit then schedule_refresh(data, event.tick) end
        end
    end
end

script.on_event(e.on_player_rotated_entity, on_entity_reoriented)
script.on_event(e.on_player_flipped_entity, on_entity_reoriented)
script.on_event(e.on_blueprint_settings_pasted, function(event)
    if event.previous_direction or event.mirrored then on_entity_reoriented(event); return end
    local entity = resolve_selected(event.entity)
    if entity and connectables[get_belt_type(entity)] then entity_modified(entity, event.tick) end
end)

---------------------------------------------------------------------------------------------------
-- Per-tick work: refreshes, destroying old renders, drawing new ones

local function draw_slice(index, allowance)
    local data = storage.data[index]
    if not (data and data.next_entities) then storage.in_progress[index] = nil; return end
    if not (data.origin and data.origin.valid) then clear(index); return end
    cache_belt_line(data, allowance)
    local queue, current = data.next_entities, data.next_index
    local surfaces = data.surfaces or {}
    data.surfaces = surfaces
    for _ = 1, allowance do
        local job = queue[current]
        if not job then break end
        queue[current] = nil
        current = current + 1
        local entity = job.entity
        if utils.can_visit(data, entity) then
            local draw = highlight_entity[get_belt_type(entity)]
            if draw and entity.direction % 4 == 0 then
                surfaces[entity.surface_index] = true
                draw(data, entity, job.lanes, job.path)
            end
        end
    end
    data.next_index = current
    if not queue[current] then finish(data) end
end

on_tick = function(event)
    local tick = event.tick
    local pending = storage.pending_loaders
    if pending then
        storage.pending_loaders = nil
        for _, change in pairs(pending) do entity_modified(change.entity, change.tick) end
    end
    local refresh_queue = storage.refresh
    for index, due in pairs(refresh_queue) do
        if due <= tick then
            local data = storage.data[index]
            if data then
                refresh(data)
            else
                refresh_queue[index] = nil
            end
        end
    end

    local maximum = get_highlight_maximum()
    if next(storage.clear) then budget.erase(storage.clear, maximum * 8) end
    if next(storage.in_progress) then budget.draw(storage.in_progress, maximum, draw_slice) end

    if not has_work() then set_tick_handler(false) end
end
