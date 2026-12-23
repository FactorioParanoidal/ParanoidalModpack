local util = require("util")

util.distance = function(p1, p2)
  local x1 = p1.x or p1[1]
  local y1 = p1.y or p1[2]
  local x2 = p2.x or p2[1]
  local y2 = p2.y or p2[2]
  return (((x1 - x2) ^ 2) + ((y1 - y2) ^ 2)) ^ 0.5
end

util.area = function(position, radius)
  local x = position[1] or position.x
  local y = position[2] or position.y
  return {{x - radius, y - radius}, {x + radius, y + radius}}
end

util.angle = function(position_1, position_2)
  local d_x = (position_2[1] or position_2.x) - (position_1[1] or position_1.x)
  local d_y = (position_2[2] or position_2.y) - (position_1[2] or position_1.y)
  return math.atan2(d_y, d_x)
end

util.get_orientation_to = function(position_1, position_2)

  -- Angle in rads
  local angle = util.angle(position_2, position_1)

  -- Convert to orientation
  local orientation = (angle / (2 * math.pi)) - 0.25
  return orientation % 1
end

-- A fresh or legacy path is dense and forward. Reverse once on the first long
-- advance, then retire from the end without shifting the remaining waypoints.
local function reverse(path, n)
  for i = 1, math.floor(n / 2) do
    local j = n + 1 - i
    path[i], path[j] = path[j], path[i]
  end
end

function util.drop_waypoints(state, count)
  if count == 0 then return end
  local path = state.path
  local n = state.path_tail or #path
  if not state.path_tail and count < n then
    if count == 1 and n <= 16 then table.remove(path, 1); return end
    reverse(path, n)
  end
  for i = n, n - count + 1, -1 do path[i] = nil end
  state.path_tail = n > count and n - count or nil
end

-- Restore the original values under the surviving keys before pairs() destroys
-- the lines. Never assume numerical iteration order on a large path.
function util.restore_waypoints(state)
  if state.path_tail then
    reverse(state.path, state.path_tail)
    state.path_tail = nil
  end
end

-- Path results arrive in forward order. Skip an obsolete prefix without
-- removing keys underneath pairs() or shifting the entire suffix per node.
function util.trim_path(path, position, goal, distance)
  local current = distance(position, goal)
  local first, length = 1, #path
  while first < length do
    local d = distance(path[first].position, goal)
    if d <= current or d <= distance(path[first + 1].position, goal) then break end
    first = first + 1
  end
  if first > 1 then
    for i = first, length do path[i - first + 1] = path[i] end
    for i = length - first + 2, length do path[i] = nil end
  end
end

return util
