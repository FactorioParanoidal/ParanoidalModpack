-- An 8x8 bucket is eight bit masks over a named surface. Bits represent indexed
-- handles, not necessarily native validity: only a missing bit can prove an empty cell.
local Index = {}
local side, max_checks = 8, 32
local band, bor, bnot, lshift = bit32.band, bit32.bor, bit32.bnot, bit32.lshift

function Index.clear(row)
  row.buckets, row.bucket_count = {}, 0
  row.left, row.right, row.top, row.bottom = nil, nil, nil, nil
end

function Index.add(row, record)
  local bx, by = math.floor(record.cx / side), math.floor(record.cy / side)
  local key = Grid.cell_key(bx, by)
  local bucket = row.buckets[key]
  if not bucket then
    bucket = { x = bx, y = by, rows = {}, count = 0 }
    row.buckets[key], row.bucket_count = bucket, row.bucket_count + 1
    row.left, row.right = math.min(row.left or bx, bx), math.max(row.right or bx, bx)
    row.top, row.bottom = math.min(row.top or by, by), math.max(row.bottom or by, by)
  end
  local y, bit = record.cy - by * side + 1, lshift(1, record.cx - bx * side)
  bucket.rows[y] = bor(bucket.rows[y] or 0, bit)
  bucket.count = bucket.count + 1
  record.bucket = key
end

function Index.remove(row, record)
  local key = record.bucket
  local bucket = row.buckets[key]
  local y, bit = record.cy - bucket.y * side + 1, lshift(1, record.cx - bucket.x * side)
  local bits = band(bucket.rows[y], bnot(bit))
  bucket.rows[y] = bits ~= 0 and bits or nil
  bucket.count = bucket.count - 1
  if bucket.count == 0 then
    row.buckets[key], row.bucket_count = nil, row.bucket_count - 1
    -- Keep a conservative envelope; for a sparse wide view we inspect occupied buckets instead.
  end
end

local function intersects(bucket, view)
  local x, y = bucket.x * side, bucket.y * side
  local first, last = math.max(0, view.left - x), math.min(side - 1, view.right - x)
  if first > last then return false end
  local mask = lshift(1, last + 1) - lshift(1, first)
  for i = math.max(1, view.top - y + 1), math.min(side, view.bottom - y + 1) do
    if band(bucket.rows[i] or 0, mask) ~= 0 then return true end
  end
  return false
end

function Index.view_has_candidates(row, view)
  local x0 = math.max(row.left, math.floor(view.left / side))
  local x1 = math.min(row.right, math.floor(view.right / side))
  local y0 = math.max(row.top, math.floor(view.top / side))
  local y1 = math.min(row.bottom, math.floor(view.bottom / side))
  if x0 > x1 or y0 > y1 then return false end
  local area = (x1 - x0 + 1) * (y1 - y0 + 1)
  if row.bucket_count < area and row.bucket_count <= max_checks then
    for _, bucket in pairs(row.buckets) do
      if intersects(bucket, view) then return true end
    end
  elseif area <= max_checks then
    for x = x0, x1 do
      for y = y0, y1 do
        local bucket = row.buckets[Grid.cell_key(x, y)]
        if bucket and intersects(bucket, view) then return true end
      end
    end
  else return true end -- uncertain, continue with the normal bounded slot scanner
  return false
end

return Index
