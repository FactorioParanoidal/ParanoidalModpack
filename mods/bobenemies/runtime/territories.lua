-- The dense array in the save is authoritative (including the flag command's
-- index). Rebuild only the spatial search accelerator after loading a map.
local cell = 128
local floor = math.floor
local current, columns, rank, serial
local M = {}

local function index(flag)
  local x, y = floor(flag.x / cell), floor(flag.y / cell)
  local column = columns[x]
  if not column then column = {}; columns[x] = column end
  local bucket = column[y]
  if not bucket then bucket = {}; column[y] = bucket end
  serial = serial + 1
  rank[flag] = serial
  bucket[#bucket + 1] = flag
end
local function prepare(flags)
  if flags == current then return end
  current, columns, rank, serial = flags, {}, {}, 0
  for _, flag in ipairs(flags) do index(flag) end
end
function M.add(flags, flag)
  prepare(flags)
  flags[#flags + 1] = flag
  index(flag)
  return flag
end

-- The old reverse scan stopped at the first (newest) flag strictly inside
-- the shortcut radius. Outside it, the oldest flag wins a distance tie.
-- Forward scans have no shortcut and exclude the outer boundary.
function M.near(flags, p, radius, shortcut)
  prepare(flags)
  local x, y = p.x, p.y
  local radius2 = radius * radius
  local first, best, best2 = nil, nil, radius2
  local early2 = shortcut and shortcut * shortcut
  local y0, y1 = floor((y - radius) / cell), floor((y + radius) / cell)
  for bx = floor((x - radius) / cell), floor((x + radius) / cell) do
    local column = columns[bx]
    if column then
      for by = y0, y1 do
        local bucket = column[by]
        if bucket then
          for i = #bucket, 1, -1 do
            local flag = bucket[i]
            if first and rank[flag] <= rank[first] then break end
            local dx, dy = flag.x - x, flag.y - y
            local d2 = dx * dx + dy * dy
            if early2 and d2 < early2 and d2 <= radius2 then
              first = flag
              break
            elseif d2 < best2 or (d2 == best2 and ((not best and shortcut) or (best and rank[flag] < rank[best]))) then
              best, best2 = flag, d2
            end
          end
        end
      end
    end
  end
  return first or best
end

-- Inspect at most the neighbouring 3x3 buckets when a nest dies. Keep the
-- order of surviving flags stable in storage, including on the next load.
function M.retire(flags, entity)
  if not flags[1] then return end
  prepare(flags)
  local p, surface = entity.position, entity.surface
  local cx, cy = floor(p.x / cell), floor(p.y / cell)
  local drop
  for x = cx - 1, cx + 1 do
    local column = columns[x]
    if column then
      for y = cy - 1, cy + 1 do
        local bucket = column[y]
        if bucket then
          for i = #bucket, 1, -1 do
            local flag = bucket[i]
            local dx, dy = flag.x - p.x, flag.y - p.y
            if dx * dx + dy * dy <= 128 * 128 then
              -- The dying entity is still counted, but only in a square that
              -- actually contains it. A lone surviving neighbour keeps its flag.
              local nearby = surface.find_entities_filtered{
                area = {{flag.x - 48, flag.y - 48}, {flag.x + 48, flag.y + 48}},
                type = "unit-spawner", force = "enemy", limit = 2,
              }
              if not nearby[1] or (not nearby[2] and nearby[1] == entity) then
                drop = drop or {}
                drop[#drop + 1] = flag
                table.remove(bucket, i)
              end
            end
          end
          if not bucket[1] then column[y] = nil end
        end
      end
      if not next(column) then columns[x] = nil end
    end
  end
  if not drop then return end
  for _, flag in ipairs(drop) do
    local low, high = 1, #flags
    while low < high do
      local mid = floor((low + high) / 2)
      if rank[flags[mid]] < rank[flag] then low = mid + 1 else high = mid end
    end
    if flags[low] == flag then table.remove(flags, low) end
    rank[flag] = nil
  end
end
return M
