-- Bounded discovery state: one required row-major sweep and at most four replaceable strips.
-- No arrays of cells, even on a zoomed-out camera. Coordinates always belong to their snapshot.
local Viewport = {}
local margin = 48 * math.sqrt(2) + 2 -- rotated 96-tile square plus target jitter

function Viewport.bounds(player, position)
  local resolution, zoom = player.display_resolution, player.zoom
  -- Only the ordinary character/game viewport has a verified HiDPI projection. Keep the
  -- conservative legacy bounds for remote controllers and zoom-to-world. GUI scale is unrelated.
  local density = 1
  if player.controller_type == defines.controllers.character and player.render_mode == defines.render_mode.game then
    density = player.display_density_scale
  end
  local divisor = 64 * zoom * density
  local w, h = resolution.width / divisor + margin, resolution.height / divisor + margin
  return math.ceil((position.x - w - 16) / 32), math.floor((position.x + w - 16) / 32),
    math.ceil((position.y - h - 16) / 32), math.floor((position.y + h - 16) / 32)
end

local function rect(l, r, t, b)
  return { left = l, right = r, top = t, bottom = b, x = l, y = t }
end

-- A 9.6.0 save may contain a partially visited, wrapping row-major scan. Drain exactly its
-- remaining slots; reinterpret neither the saved cursor nor the update cursor as a new shape.
function Viewport.adopt(v)
  if v.scan_remaining > 0 then
    local a = rect(v.left, v.right, v.top, v.bottom)
    a.cursor, a.remaining, a.width, a.count = v.scan_cursor, v.scan_remaining, v.width, v.count
    v.full = a
  end
  v.scan_cursor, v.scan_remaining = nil, nil
  v.region_generation, v.region_version = nil, nil
end

local function overlaps(a, l, r, t, b)
  return a.left <= r and l <= a.right and a.top <= b and t <= a.bottom
end

local function exposed(old, l, r, t, b)
  local strips = {}
  local function add(x0, x1, y0, y1)
    if x0 <= x1 and y0 <= y1 then strips[#strips + 1] = rect(x0, x1, y0, y1) end
  end
  add(l, math.min(r, old.left - 1), t, b)
  add(math.max(l, old.right + 1), r, t, b)
  local x0, x1 = math.max(l, old.left), math.min(r, old.right)
  add(x0, x1, t, math.min(b, old.top - 1))
  add(x0, x1, math.max(t, old.bottom + 1), b)
  return #strips > 0 and strips or nil
end

function Viewport.move(v, l, r, t, b, tick)
  if v.left == l and v.right == r and v.top == t and v.bottom == b then return false end
  if v.left and overlaps(v, l, r, t, b) and (not v.full or overlaps(v.full, l, r, t, b)) then
    local strips = exposed(v, l, r, t, b)
    -- A second small pan need not erase the first one's unfinished rows. Keep
    -- the newest exposure first. Never grow the four-rectangle budget; excess
    -- work belongs to the next required sweep, not the five-second idle timer.
    if v.strips then
      for i = v.strip_index, #v.strips do
        local old = v.strips[i]
        if old.y <= b and overlaps(old, l, r, t, b) then
          strips = strips or {}
          if #strips >= 4 then Viewport.rescan(v, tick); break end
          strips[#strips + 1] = old
        end
      end
    end
    v.strips = strips
  else -- no overlap to inherit (new camera or teleport)
    v.full, v.strips, v.rescan, v.next_scan_tick = nil, nil, nil, tick
  end
  v.strip_index = 1
  -- A player may receive just one discovery slot between successive pans. A new strip
  -- must not take the turn already owed to an interrupted full sweep.
  if not v.full or v.strip_turn == nil then v.strip_turn = true end
  v.left, v.right, v.top, v.bottom = l, r, t, b
  v.width, v.count = r - l + 1, (r - l + 1) * (b - t + 1)
  v.update_cursor = (v.update_cursor or 0) % v.count
  v.region_version = nil
  return true
end

-- Clip an interrupted snapshot in constant time, retaining row order in the overlap.
local function take(a, v)
  if a.remaining then -- only while draining a pre-update save
    local x = a.left + a.cursor % a.width
    local y = a.top + math.floor(a.cursor / a.width)
    a.cursor, a.remaining = (a.cursor + 1) % a.count, a.remaining - 1
    if x < v.left or x > v.right or y < v.top or y > v.bottom then return nil, nil, a.remaining == 0 end
    return x, y, a.remaining == 0
  end
  local l, r = math.max(a.left, v.left), math.min(a.right, v.right)
  local b = math.min(a.bottom, v.bottom)
  local x, y = a.x, a.y
  if y < v.top then x, y = l, v.top end
  x = math.max(x, l)
  if x > r then x, y = l, y + 1 end
  if l > r or y > b then return nil, nil, true end
  if x == r then a.x, a.y = a.left, y + 1 else a.x, a.y = x + 1, y end
  return x, y, x == r and y == b
end

function Viewport.rescan(v, tick)
  if v.full then v.rescan = true else v.next_scan_tick = tick end
end

function Viewport.next_probe(v, tick, interval)
  if not v.full and tick >= v.next_scan_tick then v.full = rect(v.left, v.right, v.top, v.bottom) end
  local x, y, done
  if v.strips and (v.strip_turn or not v.full) then
    v.strip_turn = false
    x, y, done = take(v.strips[v.strip_index], v)
    if done then
      v.strip_index = v.strip_index + 1
      if not v.strips[v.strip_index] then v.strips = nil end
    end
  elseif v.full then
    v.strip_turn = true
    x, y, done = take(v.full, v)
    if done then
      v.full = nil
      v.next_scan_tick = v.rescan and tick or tick + interval
      v.rescan = nil
    end
  else return nil, nil, false end
  return x, y, true -- a clipped-away tail also consumes a bounded slot
end

return Viewport
