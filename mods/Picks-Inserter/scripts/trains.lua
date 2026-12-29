-- Picklocks Inserter, Copyright (c) 2019-2026 Picklock. GPL-3.0-or-later.
local clear = require('scripts.return-items')
local states = defines.train_state
local departing = {
    [states.on_the_path] = true, [states.no_path] = true,
    [states.wait_signal] = true, [states.destination_full] = true,
}

-- A train may already have released a target when the state changes. Only
-- then fall back to the tile under that end of the arm, never its base.
local function points_at(target, wagon, box, arm, pickup)
    if target then return target == wagon end
    local point = pickup and arm.pickup_position or arm.drop_position
    local x, y = math.floor(point.x), math.floor(point.y)
    return x < box.right_bottom.x and x + 1 > box.left_top.x
       and y < box.right_bottom.y and y + 1 > box.left_top.y
end

local function around(wagon, options, seen)
    local d = math.floor(wagon.orientation * 1000 + 0.5) % 500
    if d ~= 0 and d ~= 250 then return end
    local dx, dy = 1 + options.PI_lines_to_check, 3 + options.PI_extend_length
    if d == 250 then dx, dy = dy, dx end
    local p = wagon.position
    local arms = wagon.surface.find_entities_filtered{
        area = {{p.x - dx, p.y - dy}, {p.x + dx, p.y + dy}}, type = 'inserter', force = wagon.force,
    }
    if #arms == 0 then return end
    local box = wagon.bounding_box
    for i = 1, #arms do
        local arm = arms[i]
        local unit = arm.unit_number
        if not seen[unit] and arm.held_stack.valid_for_read then
            local unloading = points_at(arm.pickup_target, wagon, box, arm, true)
            if unloading or points_at(arm.drop_target, wagon, box, arm, false) then
                seen[unit] = true
                clear(arm, options, unloading)
            end
        end
    end
end

return function(event, options)
    if event.old_state ~= states.wait_station then return end
    local train = event.train
    if not (train.valid and departing[train.state]) then return end
    local seen = {}
    -- Unloaders of an empty train still need a chance to return their hand.
    for _, wagon in pairs(train.cargo_wagons) do
        if wagon.valid then around(wagon, options, seen) end
    end
end
