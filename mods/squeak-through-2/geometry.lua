-- Pure bounding-box operations. Never change a corner in place: character variants,
-- map collision boxes and a prototype's selection box can share the same Lua tables.
local Geometry = {}
local function corners(box)
    if not box then return end
    local lt, rb = box.left_top or box[1], box.right_bottom or box[2]
    if not (lt and rb) then return end
    return lt.x or lt[1], lt.y or lt[2], rb.x or rb[1], rb.y or rb[2], box.orientation or box[3] or 0
end

local function point(original, x, y)
    local p = {}
    if original.x ~= nil then p.x = x else p[1] = x end
    if original.y ~= nil then p.y = y else p[2] = y end
    return p
end

local function replacement(box, x1, y1, x2, y2)
    local copy = {}
    for key, value in pairs(box) do copy[key] = value end
    local lt, rb = box.left_top and 'left_top' or 1, box.right_bottom and 'right_bottom' or 2
    copy[lt], copy[rb] = point(box[lt], x1, y1), point(box[rb], x2, y2)
    return copy
end

function Geometry.same(a, b)
    if a == b then return true end
    local ax, ay, ar, ab, ao = corners(a)
    local bx, by, br, bb, bo = corners(b)
    if not (ax and ay and ar and ab and bx and by and br and bb) then return false end
    return ax == bx and ay == by and ar == br and ab == bb and ao == bo
end

function Geometry.character(box)
    local x1, y1, x2, y2 = corners(box)
    if not (x1 and y1 and x2 and y2) then return end
    local step = 1 / 256
    return replacement(box, math.min(0, x1 + step), math.min(0, y1 + step),
        math.max(0, x2 - step), math.max(0, y2 - step))
end

-- tile_width/height default to the ceiling of the original span. Use the actual build
-- footprint instead of treating *every* half-tile as an interior grid line. A full-size
-- edge at exactly ±0.5 used to survive trimming, leaving no passage between two chests.
local function axis(lo, hi, size, inset)
    local half = size / 2
    -- Deliberate overhangs and degenerate axes are not ordinary tile borders.
    if half <= 0 or lo < -half or hi > half or lo > 0 or hi < 0 then return lo, hi end
    local edge = math.max(0, half - inset)
    return math.max(lo, -edge), math.min(hi, edge)
end

function Geometry.trim(prototype, limit)
    local box = prototype.collision_box
    local x1, y1, x2, y2, orientation = corners(box)
    if not (x1 and y1 and x2 and y2) then return end
    local left, top, right, bottom, width, height
    if prototype.type == 'tree' then
        left, top = math.max(x1, -limit), math.max(y1, -limit)
        right, bottom = math.min(x2, limit), math.min(y2, limit)
    else
        -- Do not project a rotated local rectangle onto an axis-aligned build grid.
        if orientation ~= 0 then return end
        width = prototype.tile_width or math.ceil(x2 - x1)
        height = prototype.tile_height or math.ceil(y2 - y1)
        left, right = axis(x1, x2, width, 0.5 - limit)
        top, bottom = axis(y1, y2, height, 0.5 - limit)
    end
    if left == x1 and right == x2 and top == y1 and bottom == y2 then return end
    return {
        box = replacement(box, left, top, right, bottom),
        -- Keep the original snapping parity if an asymmetric edit crosses an integer.
        width = width and not prototype.tile_width and math.ceil(right - left) ~= width and width or nil,
        height = height and not prototype.tile_height and math.ceil(bottom - top) ~= height and height or nil
    }
end

return Geometry
