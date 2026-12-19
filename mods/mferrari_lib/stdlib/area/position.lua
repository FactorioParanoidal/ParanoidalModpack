--- Position module. Keep the global API for older consumers.
require '__mferrari_lib__/stdlib/core'
local direction = require '__mferrari_lib__/lib_direction'
Position = {_epsilon = 1.19e-07}
local Position = Position

-- Unpack both Factorio position formats without allocating temporary tables.
local function xy(pos)
    if not pos then error('missing position argument', 3) end
    if pos.x ~= nil then return pos.x, pos.y end
    return pos[1], pos[2]
end
Position.xy = xy

function Position.construct(x, y)
    fail_if_missing(x, 'missing x position argument')
    fail_if_missing(y, 'missing y position argument')
    return {x = x, y = y}
end

function Position.to_table(pos)
    local x, y = xy(pos)
    if pos.x ~= nil then return pos end
    return {x = x, y = y}
end

function Position.copy(pos)
    local x, y = xy(pos)
    return {x = x, y = y}
end

function Position.offset(pos, dx, dy)
    local x, y = xy(pos)
    return {x = x + dx, y = y + dy}
end

function Position.add(a, b) return Position.offset(a, xy(b)) end

function Position.subtract(a, b)
    local dx, dy = xy(b)
    return Position.offset(a, -dx, -dy)
end

function Position.translate(pos, heading, distance)
    fail_if_missing(heading, 'missing direction argument')
    fail_if_missing(distance, 'missing distance argument')
    local x, y = direction.components(heading, distance)
    if x then return Position.offset(pos, x, y) end
end

function Position.expand_to_area(pos, radius)
    local x, y = xy(pos)
    return {left_top = {x = x - radius, y = y - radius}, right_bottom = {x = x + radius, y = y + radius}}
end

local function delta(a, b)
    local x, y = xy(a)
    local u, v = xy(b)
    return x - u, y - v
end

function Position.distance_squared(a, b)
    local x, y = delta(a, b)
    return x * x + y * y
end

function Position.distance(a, b) return math.sqrt(Position.distance_squared(a, b)) end

function Position.manhattan_distance(a, b)
    local x, y = delta(a, b)
    return math.abs(x) + math.abs(y)
end

function Position.equals(a, b)
    if not a or not b then return false end
    if a == b then return true end
    local x, y = xy(a)
    local u, v = xy(b)
    if not (x and y and u and v) then return false end
    return math.abs(x - u) < Position._epsilon and math.abs(y - v) < Position._epsilon
end

function Position.tostring(pos)
    local x, y = xy(pos)
    return 'Position {x = '..x..', y = '..y..'}'
end

return Position
