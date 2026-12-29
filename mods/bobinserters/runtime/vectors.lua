-- Relative positions use the 1x1 inserter grid, even for wide crane bodies.
-- The order here is also the public remote interface and the saved preset format.
local V = {tiles = {}, offsets = {}, tile_ids = {}, offset_ids = {}, step = 0.2}
local direction = defines.direction
local abs, max, floor, ceil = math.abs, math.max, math.floor, math.ceil
local function round(n) return n < 0 and ceil(n - 0.5) or floor(n + 0.5) end
local function sign(n) return n < -0.01 and -1 or n > 0.01 and 1 or 0 end
local function register(points, ids, x, y, step)
  local index = #points + 1
  points[index] = {x = x * step, y = y * step}
  ids[y] = ids[y] or {}
  ids[y][x] = index
end
for y = -2, 2 do
  for x = -2, 2 do register(V.tiles, V.tile_ids, x, y, 1) end
end
for y = -3, 3 do
  for x = -3, 3 do
    if abs(x) == 3 or abs(y) == 3 then register(V.tiles, V.tile_ids, x, y, 1) end
  end
end
for y = -1, 1 do
  for x = -1, 1 do register(V.offsets, V.offset_ids, x, y, V.step) end
end

local function index(x, y, offset)
  local step = offset and V.step or 1
  local row = (offset and V.offset_ids or V.tile_ids)[round(y / step)]
  local i = row and row[round(x / step)]
  local target = i and (offset and V.offsets or V.tiles)[i]
  return target and abs(target.x - x) < 0.1 and abs(target.y - y) < 0.1 and i or false
end
function V.index(p, offset)
  return p and index(p.x, p.y, offset) or false
end
function V.name(entity)
  if not (entity and entity.valid) then return end
  local kind = entity.type
  if kind == "inserter" then return entity.name end
  if kind == "entity-ghost" and entity.ghost_type == "inserter" then return entity.ghost_name end
end

-- Only immutable prototype data is cached here, never technology or blacklist state.
local shapes = {}
function V.shape(name)
  local shape = shapes[name]
  if shape == nil then
    local proto = prototypes.entity[name]
    shape = false
    if proto and proto.type == "inserter" and proto.allow_custom_vectors then
      local w, h = proto.tile_width, proto.tile_height
      shape = {slim = w == 1 and h == 0, skip = w == 0 or h == 0}
      if not shape.skip and (w > 1 or h > 1) then
        shape.x, shape.y = (w - 1) / 2, (h - 1) / 2
      end
    end
    shapes[name] = shape
  end
  return shape
end
function V.editable(entity, name)
  name = name or V.name(entity)
  if not name or storage.bobmods.inserters.blacklist[name] then return end
  return V.shape(name)
end
local function spans(entity, shape)
  if not shape.x then return 0, 0 end
  local d = entity.direction
  if d == direction.east or d == direction.west then return shape.y, shape.x end
  return shape.x, shape.y
end
local function slim_delta(entity, shape, pickup)
  if not shape.slim then return 0, 0 end
  local d, v = entity.direction, pickup and -0.5 or 0.5
  if d == direction.north then return 0, v end
  if d == direction.south then return 0, -v end
  if d == direction.east then return -v, 0 end
  if d == direction.west then return v, 0 end
  return 0, 0
end
local function to_grid(n, span)
  if n > span + 0.01 then return n - span end
  if n < -span - 0.01 then return n + span end
  return 0
end
local function from_grid(n, span, prev)
  if n > 0.01 then return n + span end
  if n < -0.01 then return n - span end
  -- A zero can refer to any column within the crane. Keep that column.
  if abs(prev) <= span + 0.01 then return prev end
  local base = span % 1 == 0 and 0 or 0.5
  return prev < 0 and -base or base
end
local function relative(entity, shape, pickup, position)
  position = position or entity.position
  local p = pickup and entity.pickup_position or entity.drop_position
  local x, y = p.x - position.x, p.y - position.y
  if shape.x then
    local sx, sy = spans(entity, shape)
    x, y = to_grid(x, sx), to_grid(y, sy)
    if pickup then x, y = round(x), round(y) end
  elseif shape.slim then
    local dx, dy = slim_delta(entity, shape, pickup)
    x, y = x + dx, y + dy
  end
  return x, y
end
local function absolute(entity, shape, pickup, point, prev, origin)
  local x, y = point.x, point.y
  if shape.x then
    local sx, sy = spans(entity, shape)
    x, y = from_grid(x, sx, prev.x - origin.x), from_grid(y, sy, prev.y - origin.y)
  elseif shape.slim then
    local dx, dy = slim_delta(entity, shape, pickup)
    x, y = x - dx, y - dy
  end
  return {x = origin.x + x, y = origin.y + y}
end
function V.pickup(entity, shape)
  local x, y = relative(entity, shape, true)
  return {x = x, y = y}
end
function V.drop(entity, shape)
  local x, y = relative(entity, shape, false)
  local tx, ty = round(x), round(y)
  return {x = tx, y = ty}, {x = x - tx, y = y - ty}
end
local function ordinary_axis(n, cross)
  return cross == 0 and (abs(n) == 1 or abs(abs(n) - 1.2) < 0.005)
end
function V.for_research(entity, shape)
  local origin, pickup, drop = entity.position, entity.pickup_position, entity.drop_position
  local px, py = pickup.x - origin.x, pickup.y - origin.y
  local dx, dy = drop.x - origin.x, drop.y - origin.y
  if shape.x then
    local sx, sy = spans(entity, shape)
    px, py = to_grid(px, sx), to_grid(py, sy)
    dx, dy = to_grid(dx, sx), to_grid(dy, sy)
  elseif ((px == 0 and abs(py) == 1) or (py == 0 and abs(px) == 1))
    and (ordinary_axis(dx, dy) or ordinary_axis(dy, dx)) then
    return -- standard cardinal 1x1 case: no temporary positions or direction query
  end
  local tx, ty = round(dx), round(dy)
  local d = entity.direction
  return {x = round(px), y = round(py)}, {x = tx, y = ty},
    {x = V.step * sign(dx - tx), y = V.step * sign(dy - ty)}, d == direction.north or d == direction.south
end
function V.combine(tile, offset) return {x = tile.x + offset.x, y = tile.y + offset.y} end
function V.range(p, n)
  return {x = abs(p.x) > 0.1 and sign(p.x) * n or 0, y = abs(p.y) > 0.1 and sign(p.y) * n or 0}
end
local function adjust_axis(a, b, delta, cross_delta, next_a)
  if a * next_a < 0 then return -delta end
  if a == 0 and next_a ~= 0 then return next_a * b > 0 and cross_delta or -cross_delta end
  if a ~= 0 and next_a == 0 then return 0 end
  return delta
end
function V.redirect(tile, offset, target)
  local x = adjust_axis(tile.x, tile.y, offset.x, offset.y, target.x)
  local y = adjust_axis(tile.y, tile.x, offset.y, offset.x, target.y)
  return {x = sign(x) * V.step, y = sign(y) * V.step}
end
function V.orient(p, d)
  -- The saved template faces south, not north.
  if d == direction.west then return {x = -p.y, y = p.x} end
  if d == direction.north then return {x = -p.x, y = -p.y} end
  if d == direction.east then return {x = p.y, y = -p.x} end
  return {x = p.x, y = p.y}
end
local function radius(x, y)
  local n = max(abs(x), abs(y))
  return n > 2.1 and 3 or n > 1.1 and 2 or 1
end
function V.radius(p) return radius(p.x, p.y) end

-- Poll both hands against one origin without allocating pickup, drop and offset tables.
-- Only a changed tile needs a layout check. Off-grid positions still have a radius.
function V.selection(entity, shape, previous)
  local origin = entity.position
  local px, py = relative(entity, shape, true, origin)
  local dx, dy = relative(entity, shape, false, origin)
  local tx, ty = round(dx), round(dy)
  local p, d, o = index(px, py), index(tx, ty), index(dx - tx, dy - ty, true)
  if p == previous.pickup and d == previous.drop then return p, d, o end
  return p, d, o, radius(px, py), radius(tx, ty)
end

-- Clockwise, starting at north. Rotation follows the same grid as the GUI.
local rings = {}
for radius = 1, 3 do
  local options = {}
  rings[radius] = options
  for _, stride in ipairs({1, radius, 2 * radius}) do
    if not options[stride] then
      local ring = {}
      options[stride] = ring
      for n = 0, 8 * radius - 1, stride do
        local d = floor(n / (2 * radius))
        local a = n % (2 * radius)
        local x, y = math.min(a, radius), -radius + max(a - radius, 0)
        for _ = 1, d do x, y = -y, x end
        ring[#ring + 1] = V.tiles[V.tile_ids[y][x]]
      end
    end
  end
end
function V.rotate(p, t)
  local r = V.radius(p)
  local stride = r > 1 and t.more2 and 1 or t.more and r or 2 * r
  local ring = rings[r][stride]
  for i, tile in ipairs(ring) do
    if abs(tile.x - p.x) < 0.1 and abs(tile.y - p.y) < 0.1 then return ring[i % #ring + 1] end
  end
  return ring[2] -- original fallback for off-grid positions
end

V.changed = script.generate_event_name()
function V.set(entity, shape, pickup, drop)
  local original = {pickup_position = entity.pickup_position, drop_position = entity.drop_position}
  local origin = entity.position
  if drop then entity.drop_position = absolute(entity, shape, false, drop, original.drop_position, origin) end
  if pickup then entity.pickup_position = absolute(entity, shape, true, pickup, original.pickup_position, origin) end
  entity.direction = entity.direction -- refresh the engine's pickup/drop targets
  local current = {pickup_position = entity.pickup_position, drop_position = entity.drop_position}
  script.raise_event(V.changed, {entity = entity, original_positions = original, new_positions = current})
  -- Legacy listeners are synchronous and can replace the inserter or move its hand again.
  if entity.valid then
    script.raise_event(defines.events.on_bobs_inserter_adjusted, {entity = entity, original_positions = original,
      new_positions = {pickup_position = entity.pickup_position, drop_position = entity.drop_position}})
  end
end
return V
