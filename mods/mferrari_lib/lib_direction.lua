--- @class lib_direction
local direction = {}
local count = 16
for name, value in pairs(defines.direction) do direction[name] = value end

function direction.opposite(value) return (value + 8) % count end
function direction.next(value, eight_way) return (value + (eight_way and 2 or 4)) % count end
function direction.previous(value, eight_way) return (value - (eight_way and 2 or 4)) % count end
function direction.to_orientation(value) return value / count end

-- The historical distance is measured in tile steps, not Euclidean length:
-- northeast still advances one full tile on each axis. Intermediate headings
-- follow the same convention along their longer axis.
local t = math.sqrt(2) - 1
local dx = {[0] = 0, t, 1, 1, 1, 1, 1, t, 0, -t, -1, -1, -1, -1, -1, -t}
function direction.components(value, distance)
  local x = dx[value]
  if x == nil then return end
  distance = distance or 1
  return x * distance, dx[(value - 4) % count] * distance
end

function direction.to_vector(value, distance)
  local x, y = direction.components(value, distance)
  return {x = x or 0, y = y or 0}
end

--- Positive orthogonal distance moves to the right of a cardinal heading.
function direction.to_vector_2d(value, longitudinal, orthogonal)
  if value % 4 ~= 0 then return end
  local x, y = direction.components(value)
  if x then return {x = x * longitudinal - y * orthogonal, y = y * longitudinal + x * orthogonal} end
end

-- Other mods use the global helper too.
function math_round(num, divisor)
  divisor = divisor or 1
  local scaled = num / divisor
  return (scaled >= 0 and math.floor(scaled + 0.5) or math.ceil(scaled - 0.5)) * divisor
end

function direction.from_positions(source, target, round)
  local x = (target.x or target[1]) - (source.x or source[1])
  local y = (target.y or target[2]) - (source.y or source[2])
  local result = (math.atan2(y, x) * (8 / math.pi) + 4) % count
  if round then return math_round(result) % count end
  return result
end

return direction
