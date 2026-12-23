local const = require("scripts/constants")
local utils = require("scripts/utils")
local draw = require("scripts/rendering")
local get_belt_type = utils.get_belt_type
local empty_check = utils.empty_check
local check_entity = utils.check_entity
local lane_cycle = const.lane_cycle
local side_cycle = const.side_cycle
local straight = const.straight
local underground = const.underground
local dash = const.dash
local splitter = const.splitter
local lane_splitter = const.lane_splitter
local loader = const.loader
local loader_1x1 = const.loader_1x1
local linked_belt = const.linked_belt

local function is_clockwise(entity, output)
    return (output.direction - entity.direction) % 16 == 4
end

local function get_splitter_sides(entity, belt)
    local direction = entity.direction
    local position = entity.position
    local belt_position = belt.position
    local axis = direction % 8 == 0 and "x" or "y"
    if position[axis] == belt_position[axis] then return side_cycle.both end
    return (position[axis] > belt_position[axis]) ~= (direction >= 8) and side_cycle.left or side_cycle.right
end

local function get_filter_side(data, entity)
    if not data.filter then return end
    local filter = entity.splitter_filter
    if not filter then return end
    local output_priority = entity.splitter_output_priority
    if output_priority == "none" then return end
    local matches = utils.matches_item_filter(filter, data.filter, data.filter_quality or "normal")
    return (output_priority == "left") == matches and "left" or "right"
end

local function get_input_paths(check, lanes)
    for lane, paths in pairs(check) do
        if paths[1] then
            lanes[lane] = true
        end
    end
end

local function get_input_lanes(data, entity, input)
    local check = data.checked[input.unit_number]
    local lanes = {}
    if get_belt_type(input) == "splitter" then
        for _, side_check in pairs(check) do
            get_input_paths(side_check, lanes)
        end
    else
        get_input_paths(check, lanes)
    end
    return lanes
end

local default_output = {"output", "output"}
local function get_output_lanes(data, entity, lanes, output)
    if not utils.can_visit(data, output) or entity.direction == output.direction then return lanes, default_output end
    local clockwise = is_clockwise(entity, output)
    local next_lanes = {}
    local offsets = {}
    if get_belt_type(output) == "underground-belt" then
        for lane in pairs(lanes) do
            local type = output.belt_to_ground_type == "input"
            if (clockwise == type) == (lane == 1) then
                next_lanes[clockwise and 2 or 1] = true
                offsets[lane] = "sideload"
            else
                offsets[lane] = "output"
            end
        end
    else
        if #output.belt_neighbours.inputs ~= 1 then
            for lane in pairs(lanes) do
                next_lanes[clockwise and 2 or 1] = true
                offsets[lane] = "sideload"
            end
        else
            return lanes, default_output
        end
    end
    return next_lanes, offsets
end

local function get_prev_lanes(entity, lanes, input)
    if entity.direction == input.direction then return lanes end
    local clockwise = is_clockwise(input, entity)
    for lane in pairs(lanes) do
        if clockwise == (lane == 2) then
            if get_belt_type(entity) == "underground-belt" then
                local btg_type = entity.belt_to_ground_type == "input"
                return lane_cycle[clockwise == btg_type and 2 or 3]
            else
                return lane_cycle[1]
            end
        end
    end
end

local function add_to_queue(data, entity, lanes, path, old_entity)
    if not (lanes and next(lanes) and utils.can_visit(data, entity)) then return end
    local belt_type = entity.type
    if belt_type == "entity-ghost" then
        if data.ghost then
            belt_type = entity.ghost_type
        else return end
    end
    if not const.connectables[belt_type] then return end
    local is_splitter = belt_type == "splitter"
    local sides
    if is_splitter then
        local const_sides = get_splitter_sides(entity, old_entity)
        sides = {}
        for side in pairs(const_sides) do
            sides[side] = true
        end
        if path == 2 then
            local filter_side = get_filter_side(data, entity)
            if filter_side then
                for side in pairs(const_sides) do
                    if filter_side ~= side then
                        sides[side] = nil
                    end
                end
                if not next(sides) then return end
            end
        end
    end
    local unit_number = entity.unit_number
    local checked = data.checked
    local new_lanes = {}
    for lane in pairs(lanes) do
        local check
        if checked[unit_number] then
            if is_splitter then
                -- the lane is done only when every requested side is already checked
                check = true
                for side in pairs(sides) do
                    if not checked[unit_number][side][lane][path] then
                        check = false
                        break
                    end
                end
            else
                check = checked[unit_number][lane][path]
            end
        else
            checked[unit_number] = empty_check(belt_type)
            if data.refresh_units then data.refresh_units[unit_number] = true end
        end
        if not check then
            new_lanes[lane] = true
            check_entity(data, unit_number, lane, path, sides)
        end
    end
    if next(new_lanes) then
        local next_entities = data.next_entities
        local next_len = data.next_len + 1
        data.next_len = next_len
        next_entities[next_len] = {entity = entity, lanes = new_lanes, path = path}
    end
end

-- Reverse traversal depends on the belt feeding this entity, not on the
-- orientation of its downstream neighbour. In particular a missing forward
-- output must never select inputs[1] through Lua's `and ... or` idiom.
local function enqueue_adjacent(data, entity, lanes, path, neighbours, next_lanes, curved)
    if path == 1 then
        add_to_queue(data, neighbours.outputs[1], next_lanes, path, entity)
        return
    end
    for _, input in pairs(neighbours.inputs) do
        if utils.can_visit(data, input) then
            local previous = curved and lanes or get_prev_lanes(entity, lanes, input)
            if previous then add_to_queue(data, input, previous, path, entity) end
        end
    end
end

local highlight_entity = {}

highlight_entity["transport-belt"] = function(data, entity, lanes, path)
    local direction = entity.direction
    local belt_neighbours = entity.belt_neighbours
    local output = belt_neighbours.outputs[1]
    local is_curved = entity.belt_shape ~= "straight"
    local next_lanes, lane_offsets = get_output_lanes(data, entity, lanes, output)
    for lane in pairs(lanes) do
        local offsets = straight[lane][direction]
        local lane_offset = lane_offsets[lane]
        if not is_curved then
            draw.line(data, entity, offsets.input, offsets[lane_offset])
        else
            draw.arc(data, entity, lane, entity.belt_shape == "right")
            if lane_offset == "sideload" then
                draw.line(data, entity, offsets.output, offsets[lane_offset])
            end
        end
    end
    enqueue_adjacent(data, entity, lanes, path, belt_neighbours, next_lanes, is_curved)
end

highlight_entity["underground-belt"] = function(data, entity, lanes, path)
    local direction = entity.direction
    local belt_neighbours = entity.belt_neighbours
    local output = belt_neighbours.outputs[1]
    local type = entity.belt_to_ground_type
    local is_input = type == "input"
    local next_lanes, lane_offsets = get_output_lanes(data, entity, lanes, output)
    for lane in pairs(lanes) do
        local lane_offset = is_input and "input" or lane_offsets[lane]
        draw.line(data, entity, underground[lane][direction][type], straight[lane][direction][lane_offset])
    end
    local forward = path == 1
    enqueue_adjacent(data, entity, lanes, path, belt_neighbours, next_lanes)
    local neighbour = entity.underground_belt_neighbour -- Factorio 2.1: LuaEntity::neighbours was removed
    if forward == is_input and utils.can_visit(data, neighbour) and neighbour.surface_index == entity.surface_index then
        local input_end = is_input and entity or neighbour
        local output_end = is_input and neighbour or entity
        for lane in pairs(lanes) do
            local offsets = dash[lane][direction]
            draw.dash(data, input_end, output_end, offsets.input, offsets.output)
        end
        add_to_queue(data, neighbour, lanes, path, entity)
    end
end

highlight_entity["splitter"] = function(data, entity, lanes, path)
    local direction = entity.direction
    local belt_neighbours = entity.belt_neighbours
    local forward = path == 1
    local belts = {}
    for _, belt in pairs(belt_neighbours[forward and "outputs" or "inputs"]) do
        if utils.can_visit(data, belt) then
            local overlap = get_splitter_sides(entity, belt)
            local upstream = not forward and get_belt_type(belt) == "splitter" and get_filter_side(data, belt)
            for side in pairs(overlap) do
                -- Aligned splitters share side names. With an offset, the
                -- touching output is identified in the upstream frame.
                if not upstream or (overlap == side_cycle.both and upstream == side)
                    or (overlap ~= side_cycle.both and get_splitter_sides(belt, entity)[upstream]) then
                    belts[side] = belt
                end
            end
        end
    end
    local queued
    local filter_side = get_filter_side(data, entity)
    for side in pairs(forward and side_cycle[filter_side] or side_cycle.both) do
        local next_lanes, lane_offsets = get_output_lanes(data, entity, lanes, belts[side])
        for lane in pairs(lanes) do
            local offsets = splitter[lane][direction]
            local side_offsets = offsets[side]
            local lane_offset = forward and lane_offsets[lane] or "input"
            draw.line(data, entity, side_offsets.middle, side_offsets[lane_offset])
            draw.line(data, entity, offsets.left.line, offsets.right.line)
        end
        if queued ~= belts[side] then
            local adjacent = belts[side]
            if adjacent then
                local to_visit = next_lanes
                if not forward then to_visit = get_prev_lanes(entity, lanes, adjacent) end
                add_to_queue(data, adjacent, to_visit, path, entity)
            end
            queued = adjacent
        end
    end
    for _, belt in pairs(belt_neighbours[forward and "inputs" or "outputs"]) do
        local belt_check = data.checked[belt.unit_number]
        if belt_check then
            local checked_lanes = forward and get_input_lanes(data, entity, belt) or lanes
            local _, lane_offsets = get_output_lanes(data, entity, lanes, belt)
            local sides = not forward and side_cycle[filter_side] or get_splitter_sides(entity, belt)
            for side in pairs(sides) do
                for lane in pairs(checked_lanes) do
                    local belt_path
                    if get_belt_type(belt) == "splitter" then
                        belt_path = belt_check.left[lane][path] or belt_check.right[lane][path]
                    else
                        belt_path = belt_check[lane][path]
                    end
                    if belt_path then
                        local side_offsets = splitter[lane][direction][side]
                        local lane_offset = forward and "input" or lane_offsets[lane]
                        draw.line(data, entity, side_offsets.middle, side_offsets[lane_offset])
                    end
                end
            end
        end
    end
end

highlight_entity["lane-splitter"] = function(data, entity, lanes, path)
    local direction = entity.direction
    local belt_neighbours = entity.belt_neighbours
    local output = belt_neighbours.outputs[1]
    local next_lanes, lane_offsets = get_output_lanes(data, entity, lanes, output)
    for lane in pairs(lanes) do
        local offsets = lane_splitter[lane][direction]
        local lane_offset = lane_offsets[lane]
        draw.line(data, entity, offsets.input, offsets[lane_offset])
    end
    enqueue_adjacent(data, entity, lanes, path, belt_neighbours, next_lanes)
end

highlight_entity["linked-belt"] = function(data, entity, lanes, path)
    local direction = entity.direction
    local belt_neighbours = entity.belt_neighbours
    local output = belt_neighbours.outputs[1]
    local linked_belt_neighbour = entity.linked_belt_neighbour
    local is_input = entity.linked_belt_type == "input"
    local forward = path == 1
    local next_lanes, lane_offsets = get_output_lanes(data, entity, lanes, output)
    for lane in pairs(lanes) do
        local offsets = linked_belt[lane][direction]
        local middle = offsets.middle
        local lane_offset = is_input and "input" or lane_offsets[lane]
        draw.line(data, entity, middle, offsets[lane_offset])
        draw.circle(data, entity, middle)
    end
    enqueue_adjacent(data, entity, lanes, path, belt_neighbours, next_lanes)
    if is_input == forward then
        add_to_queue(data, linked_belt_neighbour, lanes, path, entity)
    end
end

---@return fun(data: table, entity: LuaEntity, lanes: table, path: 1|2)
local function highlight_loader(loader_const)
    return function(data, entity, lanes, path)
        local direction = entity.direction
        local belt_neighbours = entity.belt_neighbours
        local output = belt_neighbours.outputs[1]
        local loader_type = entity.loader_type
        local next_lanes, lane_offsets = get_output_lanes(data, entity, lanes, output)
        for lane in pairs(lanes) do
            local offsets = loader_const[lane][direction]
            local lane_offset = lane_offsets[lane]
            draw.line(data, entity, offsets.input, offsets[lane_offset])
            draw.rectangle(data, entity, loader_const.rectangle[lane][direction][loader_type])
        end
        local forward = path == 1
        enqueue_adjacent(data, entity, lanes, path, belt_neighbours, next_lanes)
        if entity.type == "entity-ghost" then return end
        data.has_loaders = true
        if data.container_passthrough and forward == (loader_type == "input") then
            local container = entity.loader_container
            local container_type = utils.can_visit(data, container) and container.type
            if container_type == "container" or container_type == "logistic-container" or container_type == "infinity-container" then
                -- the search result depends only on the container and path, do it once per traversal
                local passthrough = data.passthrough
                if not passthrough then
                    passthrough = {{}, {}}
                    data.passthrough = passthrough
                end
                local container_number = container.unit_number --[[@as number]]
                if passthrough[path][container_number] then return end
                passthrough[path][container_number] = true
                data.containers = data.containers or {}
                data.containers[container_number] = true
                -- bounding_box is in world coordinates and already reflects
                -- the orientation of a non-square warehouse.
                local box = container.bounding_box
                local lt, rb = box.left_top, box.right_bottom
                local loaders = container.surface.find_entities_filtered{
                    area = {{lt.x - 2, lt.y - 2}, {rb.x + 2, rb.y + 2}},
                    type = {"loader", "loader-1x1"}, force = container.force,
                }
                for _, loader in pairs(loaders) do
                    local loader_container = loader.loader_container
                    if loader ~= entity and loader_container and loader_container == container and loader_type ~= loader.loader_type then
                        add_to_queue(data, loader, lane_cycle[1], path, entity)
                    end
                end
            end
        end
    end
end

highlight_entity["loader"] = highlight_loader(loader)
highlight_entity["loader-1x1"] = highlight_loader(loader_1x1)

return highlight_entity