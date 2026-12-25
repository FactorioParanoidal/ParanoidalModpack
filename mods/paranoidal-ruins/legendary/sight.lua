-- Searchlight visibility in tile coordinates. A wall casts a conservative
-- shadow, rounded outwards to the angular grid. Only rebuild when a door
-- changes. The renderer and detection share the resulting triangle strip.
local V = {}
local BINS = 192
local STEP = 2 * math.pi / BINS
local function index(n) return 1 + n % BINS end

function V.horizon(walls, x, y, radius)
  local h = {}
  for i = 1, BINS do h[i] = radius end
  for key in pairs(walls) do
    local tx, ty = key:match("^(-?%d+),(-?%d+)$")
    local dx, dy = tonumber(tx) + 0.5 - x, tonumber(ty) + 0.5 - y
    local ax, ay = math.max(0, math.abs(dx) - 0.5), math.max(0, math.abs(dy) - 0.5)
    local limit = math.sqrt(ax * ax + ay * ay)
    if limit < radius and limit > 0 then
      local a = math.atan2(dy, dx)
      local span = math.asin(math.sqrt(0.5 / (dx * dx + dy * dy)))
      for n = math.floor((a - span) / STEP), math.floor((a + span) / STEP) do
        local i = index(n)
        h[i] = math.min(h[i], limit)
      end
    end
  end
  return h
end

local function point(angle, r) return { x = math.cos(angle) * r, y = math.sin(angle) * r } end

function V.strip(h, angle, half)
  local a, b = angle - half, angle + half
  local first, last = math.floor(a / STEP), math.ceil(b / STEP)
  local v = { point(a, h[index(first)]) }
  for n = first + 1, last - 1 do
    v[#v + 1] = { x = 0, y = 0 }
    v[#v + 1] = point(n * STEP, math.min(h[index(n - 1)], h[index(n)]))
  end
  v[#v + 1] = { x = 0, y = 0 }
  v[#v + 1] = point(b, h[index(last - 1)])
  return v
end

function V.contains(v, dx, dy)
  local left, right = v[1], v[#v]
  if left.x * dy <= left.y * dx or right.x * dy >= right.y * dx then return false end
  for i = 3, #v, 2 do
    local p, q = v[i - 2], v[i]
    if q.x * dy <= q.y * dx then
      return (q.x - p.x) * (dy - p.y) > (q.y - p.y) * (dx - p.x)
    end
  end
  return false
end

return V
