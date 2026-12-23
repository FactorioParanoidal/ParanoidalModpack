local Shapes = require('scripts.shapes')
local function selected(player)
    if not player.is_cursor_blueprint() then return end
    local stack = player.cursor_stack
    if stack and stack.valid and stack.valid_for_read then
        while stack.is_blueprint_book do
            local index = stack.active_index
            local inventory = stack.get_inventory(defines.inventory.item_main)
            if not index or index < 1 or not inventory or index > #inventory then return end
            stack = inventory[index]
            if not stack.valid_for_read then return end
        end
        if stack.is_blueprint and stack.is_blueprint_setup() then return stack end
        return
    end
    local record, seen = player.cursor_record, {}
    while record and record.valid and record.type == 'blueprint-book' do
        if seen[record] then return end
        seen[record] = true
        record = record.get_selected_record(player)
    end
    if record and record.valid and record.type == 'blueprint' and record.is_blueprint_setup() then
        if record.valid_for_write then return record end
        MergingChests.notify(player, 'read-only-blueprint')
    end
end

local function rotate(v, sign)
    if v then return {x = -sign * (v.y or v[2]), y = sign * (v.x or v[1])} end
end

local oriented = {
    car = true, locomotive = true, ['artillery-wagon'] = true, ['cargo-wagon'] = true,
    ['fluid-wagon'] = true, ['infinity-cargo-wagon'] = true
}

local function transpose(entry, proto)
    local shape = Shapes.get(entry.name)
    if not shape then return not MergingChests.get_merged_chest_info(entry.name) end
    local rotated = Shapes.transpose(shape)
    if not rotated then return false end
    if rotated.name ~= entry.name then
        local target = prototypes.entity[rotated.name]
        if not target or target.type ~= proto.type or target.logistic_mode ~= proto.logistic_mode then return false end
        -- An add-on may use different overrides on the two axes. Do not silently drop
        -- filtered slots, a bar, or insert requests in the smaller inventory.
        local quality = entry.quality or 'normal'
        if entry.bar or entry.filters or entry.items or entry.request_filters then
            if target.inventory_type ~= proto.inventory_type or
                target.get_inventory_size(defines.inventory.chest, quality) ~= proto.get_inventory_size(defines.inventory.chest, quality) then return false end
        end
        entry.name = rotated.name
    end
    return true
end

local function turn(event, sign)
    local player = game.get_player(event.player_index)
    if not player or player.controller_type == defines.controllers.spectator then return end
    local group = player.permission_group or game.permissions.get_group(0)
    if not group or not group.allows_action(defines.input_action.setup_blueprint) then return end
    local bp = selected(player)
    if not bp then return end

    -- Work on the returned tables first. Nothing in the actual stack or shared record
    -- is changed when a later row has no matching transposed prototype.
    local entries, tiles = bp.get_blueprint_entities(), bp.get_blueprint_tiles()
    if not (entries or tiles) then return end
    for _, entry in ipairs(entries or {}) do
        local proto = prototypes.entity[entry.name]
        if not proto or not transpose(entry, proto) then
            MergingChests.notify(player, 'no-rotated-shape')
            return
        end
        entry.position = rotate(entry.position, sign)
        entry.pickup_position = rotate(entry.pickup_position, sign)
        entry.drop_position = rotate(entry.drop_position, sign)
        if entry.orientation or oriented[proto.type] then
            entry.orientation = ((entry.orientation or 0) + sign / 4) % 1
        end
        if proto.supports_direction and (entry.direction or not oriented[proto.type]) then
            entry.direction = ((entry.direction or 0) + sign * 4) % 16
        end
    end
    for _, tile in ipairs(tiles or {}) do
        local p = rotate(tile.position, sign)
        -- Tiles use the top-left corner, not the center used by entities.
        if sign == 1 then p.x = p.x - 1 else p.y = p.y - 1 end
        tile.position = p
    end

    local size = bp.blueprint_snap_to_grid
    if size then
        if size.x < 1 or size.y < 1 then return end
        local offset = bp.blueprint_absolute_snapping and bp.blueprint_position_relative_to_grid
        if size.x ~= size.y then bp.blueprint_snap_to_grid = {x = size.y, y = size.x} end
        if offset then
            local p = rotate(offset, sign)
            bp.blueprint_position_relative_to_grid = {x = p.x % size.y, y = p.y % size.x}
        end
    end
    -- Maintain one origin for entities, custom inserter vectors, tile corners and grid.
    -- Keep entity numbers, wires, tags, filters and request arrays on their original rows.
    if entries then bp.set_blueprint_entities(entries, false) end
    if tiles then bp.set_blueprint_tiles(tiles) end
end

script.on_event(MergingChests.custom_input_names.rotate_blueprint_clockwise, function(event) turn(event, 1) end)
script.on_event(MergingChests.custom_input_names.rotate_blueprint_counterclockwise, function(event) turn(event, -1) end)
