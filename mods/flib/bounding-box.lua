--- Utilities for manipulating bounding boxes. Both a box and each of its
--- positions may use named or numbered coordinates. Transformations return
--- independent corners in the syntax of the first box.
--- ```lua
--- local flib_bounding_box = require("__flib__.bounding-box")
--- ```
--- @class flib_bounding_box
local flib_bounding_box = {}

local function bounds(box)
  local a, b = box.left_top or box[1], box.right_bottom or box[2]
  return a.x or a[1], a.y or a[2], b.x or b[1], b.y or b[2]
end

local function point(template, x, y)
  if template.x then return { x = x, y = y } end
  return { x, y }
end

local function like(box, l, t, r, b)
  if box.left_top then
    return {
      left_top = point(box.left_top, l, t),
      right_bottom = point(box.right_bottom, r, b),
      orientation = box.orientation,
    }
  end
  return { point(box[1], l, t), point(box[2], r, b) }
end

local function at_position(pos, l, t, r, b)
  if pos.x then return { left_top = { x = l, y = t }, right_bottom = { x = r, y = b } } end
  return { { l, t }, { r, b } }
end

-- Only oriented boxes need projections. Keep quarter turns exact so that
-- touching edges are not mistaken for overlapping boxes.
local function axes(orientation)
  local turns = orientation % 1
  if turns == 0 then return 1, 0 end
  if turns == 0.25 then return 0, 1 end
  if turns == 0.5 then return -1, 0 end
  if turns == 0.75 then return 0, -1 end
  local angle = turns * (2 * math.pi)
  return math.cos(angle), math.sin(angle)
end

local function local_point(box, l, t, r, b, x, y)
  if not box.orientation or box.orientation == 0 then return x, y end
  local cx, cy = (l + r) / 2, (t + b) / 2
  local c, s = axes(box.orientation)
  local dx, dy = x - cx, y - cy
  return cx + dx * c + dy * s, cy - dx * s + dy * c
end

-- Project the second box onto the first box's two axes. The center is
-- expressed relative to the first center; the radii use the relative angle.
local function projected(box, l, t, r, b, other)
  local a, d, x, y = bounds(other)
  if not box.orientation and not other.orientation then return a, d, x, y end
  local cx, cy = local_point(box, l, t, r, b, (a + x) / 2, (d + y) / 2)
  local c, s = axes((other.orientation or 0) - (box.orientation or 0))
  local w, h = (x - a) / 2, (y - d) / 2
  local rx, ry = math.abs(c) * w + math.abs(s) * h, math.abs(s) * w + math.abs(c) * h
  return cx - rx, cy - ry, cx + rx, cy + ry
end

local function expand(box, l, t, r, b, x1, y1, x2, y2)
  local left, top = math.min(l, x1), math.min(t, y1)
  local right, bottom = math.max(r, x2), math.max(b, y2)
  if box.orientation and box.orientation ~= 0 then
    -- Move the new center along the rotated axes, not along the world axes.
    local dx, dy = (left + right - l - r) / 2, (top + bottom - t - b) / 2
    local c, s = axes(box.orientation)
    local ox, oy = dx * (c - 1) - dy * s, dx * s + dy * (c - 1)
    return like(box, left + ox, top + oy, right + ox, bottom + oy)
  end
  return like(box, left, top, right, bottom)
end

--- Expand to tile boundaries along the box axes.
--- @param box BoundingBox
--- @return BoundingBox
function flib_bounding_box.ceil(box)
  local l, t, r, b = bounds(box)
  return like(box, math.floor(l), math.floor(t), math.ceil(r), math.ceil(b))
end

--- @param box BoundingBox
--- @return MapPosition
function flib_bounding_box.center(box)
  local l, t, r, b = bounds(box)
  return point(box.left_top or box[1], (l + r) / 2, (t + b) / 2)
end

--- @param box1 BoundingBox
--- @param box2 BoundingBox
--- @return boolean
function flib_bounding_box.contains_box(box1, box2)
  local l, t, r, b = bounds(box1)
  local x1, y1, x2, y2 = projected(box1, l, t, r, b, box2)
  return l <= x1 and t <= y1 and r >= x2 and b >= y2
end

--- @param box BoundingBox
--- @param pos MapPosition
--- @return boolean
function flib_bounding_box.contains_position(box, pos)
  local l, t, r, b = bounds(box)
  local x, y = local_point(box, l, t, r, b, pos.x or pos[1], pos.y or pos[2])
  return l <= x and t <= y and r >= x and b >= y
end

--- @param box BoundingBox
--- @return BoundingBox
function flib_bounding_box.ensure_explicit(box)
  local l, t, r, b = bounds(box)
  return { left_top = { x = l, y = t }, right_bottom = { x = r, y = b }, orientation = box.orientation }
end

--- Return the two local corners. Factorio's shorthand does not encode orientation.
--- @param box BoundingBox
--- @return BoundingBox
function flib_bounding_box.ensure_short(box)
  local l, t, r, b = bounds(box)
  return { { l, t }, { r, b } }
end

--- @param box1 BoundingBox
--- @param box2 BoundingBox
--- @return BoundingBox
function flib_bounding_box.expand_to_contain_box(box1, box2)
  local l, t, r, b = bounds(box1)
  return expand(box1, l, t, r, b, projected(box1, l, t, r, b, box2))
end

--- @param box BoundingBox
--- @param pos MapPosition
--- @return BoundingBox
function flib_bounding_box.expand_to_contain_position(box, pos)
  local l, t, r, b = bounds(box)
  local x, y = local_point(box, l, t, r, b, pos.x or pos[1], pos.y or pos[2])
  return expand(box, l, t, r, b, x, y, x, y)
end

--- Shrink to tile boundaries along the box axes.
--- @param box BoundingBox
--- @return BoundingBox
function flib_bounding_box.floor(box)
  local l, t, r, b = bounds(box)
  return like(box, math.ceil(l), math.ceil(t), math.floor(r), math.floor(b))
end

--- @param center MapPosition
--- @param width number
--- @param height number
--- @return BoundingBox
function flib_bounding_box.from_dimensions(center, width, height)
  local x, y = center.x or center[1], center.y or center[2]
  return at_position(center, x - width / 2, y - height / 2, x + width / 2, y + height / 2)
end

--- Create a 1x1 box, optionally snapped to the containing tile.
--- @param pos MapPosition
--- @param snap boolean?
--- @return BoundingBox
function flib_bounding_box.from_position(pos, snap)
  local x, y = pos.x or pos[1], pos.y or pos[2]
  if snap then
    x, y = math.floor(x), math.floor(y)
  else
    x, y = x - 0.5, y - 0.5
  end
  return at_position(pos, x, y, x + 1, y + 1)
end

--- @param box BoundingBox
--- @return number
function flib_bounding_box.height(box)
  local a, b = box.left_top or box[1], box.right_bottom or box[2]
  return (b.y or b[2]) - (a.y or a[2])
end

local function overlaps_on_axes(box, other)
  local l, t, r, b = bounds(box)
  local x1, y1, x2, y2 = projected(box, l, t, r, b, other)
  return l < x2 and x1 < r and t < y2 and y1 < b
end

--- Check for overlap, excluding contact at an edge.
--- @param box1 BoundingBox
--- @param box2 BoundingBox
--- @return boolean
function flib_bounding_box.intersects_box(box1, box2)
  return overlaps_on_axes(box1, box2) and (box1.orientation == box2.orientation or overlaps_on_axes(box2, box1))
end

--- @param box BoundingBox
--- @param delta MapPosition
--- @return BoundingBox
function flib_bounding_box.move(box, delta)
  local l, t, r, b = bounds(box)
  local dx, dy = delta.x or delta[1], delta.y or delta[2]
  return like(box, l + dx, t + dy, r + dx, b + dy)
end

--- @param box BoundingBox
--- @param pos MapPosition
--- @return BoundingBox
function flib_bounding_box.recenter_on(box, pos)
  local l, t, r, b = bounds(box)
  local rx, ry = (r - l) / 2, (b - t) / 2
  local x, y = pos.x or pos[1], pos.y or pos[2]
  return like(box, x - rx, y - ry, x + rx, y + ry)
end

--- Positive deltas grow the box on all sides; negative deltas shrink it.
--- @param box BoundingBox
--- @param delta number
--- @return BoundingBox
function flib_bounding_box.resize(box, delta)
  local l, t, r, b = bounds(box)
  return like(box, l - delta, t - delta, r + delta, b + delta)
end

--- Rotate 90 degrees about the center.
--- @param box BoundingBox
--- @return BoundingBox
function flib_bounding_box.rotate(box)
  local l, t, r, b = bounds(box)
  local cx, cy = (l + r) / 2, (t + b) / 2
  local rx, ry = (b - t) / 2, (r - l) / 2
  return like(box, cx - rx, cy - ry, cx + rx, cy + ry)
end

--- Expand to a square with the same center.
--- @param box BoundingBox
--- @return BoundingBox
function flib_bounding_box.square(box)
  local l, t, r, b = bounds(box)
  local cx, cy = (l + r) / 2, (t + b) / 2
  local radius = math.max(r - l, b - t) / 2
  return like(box, cx - radius, cy - radius, cx + radius, cy + radius)
end

--- @param box BoundingBox
--- @return number
function flib_bounding_box.width(box)
  local a, b = box.left_top or box[1], box.right_bottom or box[2]
  return (b.x or b[1]) - (a.x or a[1])
end

return flib_bounding_box
