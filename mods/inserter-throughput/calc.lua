local abs = math.abs
local sqrt = math.sqrt
local atan2 = math.atan2
local ceil = math.ceil
local floor = math.floor
local max = math.max
local full_circle_in_radians = math.pi * 2
local item_size_on_belt = 0.25 -- in tiles

-- Same idealized spacing model, without visiting every intervening tick.
-- After the first item, there is at most one placement per tick. The last placement also
-- needs the belt to have advanced strictly more than (remaining - 1) item widths by its next move.
local function get_belt_penalty(belt_speed, stack_size)
    local remaining = stack_size - 1
    return max(remaining, floor((remaining - 1) * item_size_on_belt / belt_speed))
end

local function calc(rotation_speed, extension_speed, pickup_x, pickup_y, drop_x, drop_y, stack_size, pickup_belt_speed, drop_belt_speed, drop_stack)
    if pickup_belt_speed == 0 or drop_belt_speed == 0 or stack_size <= 0 then return 0 end
    drop_stack = drop_stack or 1

    local pickup_length = sqrt(pickup_x * pickup_x + pickup_y * pickup_y)
    local drop_length = sqrt(drop_x * drop_x + drop_y * drop_y)
    local rotation_ticks = 0
    if pickup_length > 0 and drop_length > 0 then
        local cross = pickup_x * drop_y - pickup_y * drop_x
        local dot = pickup_x * drop_x + pickup_y * drop_y
        local angle = atan2(abs(cross), dot) / full_circle_in_radians
        if angle > 0 then
            if rotation_speed <= 0 then return 0 end
            rotation_ticks = ceil(angle / rotation_speed) - 1
        end
    end
    -- Match the measured 2.1.24 angular thresholds; radial timing at exact multiples
    -- can still differ by one tick per leg. Rotation and extension overlap.
    local reach_difference = abs(pickup_length - drop_length)
    if reach_difference > 0 and extension_speed <= 0 then return 0 end
    local extension_ticks = reach_difference > 0 and floor(reach_difference / extension_speed) or 0
    local ticks_per_cycle = 2 * max(1, rotation_ticks, extension_ticks)
    if pickup_belt_speed and (stack_size > 1) then
        ticks_per_cycle = ticks_per_cycle + get_belt_penalty(pickup_belt_speed, stack_size)
    end
    if drop_belt_speed and stack_size > drop_stack then
        ticks_per_cycle = ticks_per_cycle + get_belt_penalty(drop_belt_speed, ceil(stack_size / drop_stack))
    end
    -- make sure the speed is not faster than the belt's
    -- belt speed is in tiles per tick
    if drop_belt_speed then
        -- One output lane has four stack positions per tile.
        local max = drop_belt_speed * ticks_per_cycle * 4 * drop_stack
        if stack_size > max then stack_size = max end
    end
    if pickup_belt_speed then
        -- full belt = 8 items/tile
        local max = pickup_belt_speed * ticks_per_cycle * 8
        if stack_size > max then stack_size = max end
    end
    return stack_size * 60 / ticks_per_cycle -- 60 = ticks per second
end

return calc