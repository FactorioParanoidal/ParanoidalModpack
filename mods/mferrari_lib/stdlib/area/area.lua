--- Area module. Continuous dimensions, inclusive point iterators.
local Position = require '__mferrari_lib__/stdlib/area/position'
Area = {}
local Area = Area
local floor, min, max = math.floor, math.min, math.max

local function bounds(box)
    if not box then error('missing area value', 3) end
    local x, y = Position.xy(box.left_top or box[1])
    local u, v = Position.xy(box.right_bottom or box[2])
    return x, y, u, v
end

function Area.construct(x, y, u, v, orientation)
    return {left_top = Position.construct(x, y), right_bottom = Position.construct(u, v), orientation = orientation}
end

function Area.to_table(box)
    local x, y, u, v = bounds(box)
    if box.left_top and box.left_top.x and box.right_bottom and box.right_bottom.x then return box end
    return Area.construct(x, y, u, v, box.orientation)
end

function Area.size(box)
    local x, y, u, v = bounds(box)
    return math.abs((u - x) * (v - y))
end
Area.area = Area.size

function Area.inside(box, pos)
    local left, top, right, bottom = bounds(box)
    local x, y = Position.xy(pos)
    if box.orientation and box.orientation ~= 0 then
        local angle = box.orientation * 2 * math.pi
        local cos, sin = math.cos(angle), math.sin(angle)
        local cx, cy = (left + right) / 2, (top + bottom) / 2
        local dx, dy = x - cx, y - cy
        x, y = cx + dx * cos + dy * sin, cy - dx * sin + dy * cos
    end
    return x >= left and y >= top and x <= right and y <= bottom
end

local function inset(box, offset)
    local x, y, u, v = bounds(box)
    return Area.construct(x + offset, y + offset, u - offset, v - offset, box.orientation)
end

function Area.shrink(box, amount)
    if amount < 0 then error('Нельзя уменьшить область на отрицательную величину (см. Area.expand)!', 2) end
    return inset(box, amount)
end

function Area.expand(box, amount)
    if amount < 0 then error('Нельзя расширить область на отрицательную величину (см. Area.shrink)!', 2) end
    return inset(box, -amount)
end

function Area.center(box)
    local x, y, u, v = bounds(box)
    return {x = (x + u) / 2, y = (y + v) / 2}
end

function Area.offset(box, pos)
    local x, y, u, v = bounds(box)
    local dx, dy = Position.xy(pos)
    return Area.construct(x + dx, y + dy, u + dx, v + dy, box.orientation)
end

function Area.round_to_integer(box)
    local x, y, u, v = bounds(box)
    return Area.construct(floor(x), floor(y), math.ceil(u), math.ceil(v), box.orientation)
end

function Area.normalize(box)
    local x, y, u, v = bounds(box)
    return Area.construct(min(x, u), min(y, v), max(x, u), max(y, v), box.orientation)
end
Area.adjust = Area.normalize

-- Start at the supplied corner even for fractional coordinates. Reversed axes
-- have no points; callers that want sorted bounds may explicitly normalize.
function Area.iterate(box)
    local left, top, right, bottom = bounds(box)
    local x, y = left, top
    local function step()
        if y > bottom or x > right then return end
        local a, b = x, y
        x = x + 1
        if x > right then x, y = left, y + 1 end
        return a, b
    end
    return step, Area.to_table(box), 0
end

-- Emit clockwise rings, beginning east of the centre. Clip each side before
-- visiting it. A 1 x N strip takes linear time and no table of future points.
function Area.spiral_iterate(box)
    local left, top, right, bottom = bounds(box)
    local width, height = floor(right - left) + 1, floor(bottom - top) + 1
    local cx, cy = floor(width / 2), floor(height / 2)
    local last = max(cx, cy)
    local radius, side, at, stop, stride = 0, 4, 0, -1, 1
    local function step()
        if width <= 0 or height <= 0 then return end
        if radius == 0 then
            radius, side = 1, 0
            return left + cx, top + cy
        end
        while true do
            if (stride > 0 and at <= stop) or (stride < 0 and at >= stop) then
                local p = at
                at = at + stride
                if side == 1 then return left + cx + radius, top + p end
                if side == 2 then return left + p, top + cy + radius end
                if side == 3 then return left + cx - radius, top + p end
                return left + p, top + cy - radius
            end
            if side == 4 then radius, side = radius + 1, 0 end
            if radius > last then return end
            side = side + 1
            if side == 1 and cx + radius < width then
                at, stop, stride = max(0, cy - radius + 1), min(height - 1, cy + radius), 1
            elseif side == 2 and cy + radius < height then
                at, stop, stride = min(width - 1, cx + radius - 1), max(0, cx - radius), -1
            elseif side == 3 and cx >= radius then
                at, stop, stride = min(height - 1, cy + radius - 1), max(0, cy - radius), -1
            elseif side == 4 and cy >= radius then
                at, stop, stride = max(0, cx - radius + 1), min(width - 1, cx + radius), 1
            end
        end
    end
    return step, Area.to_table(box), 0
end

return Area
