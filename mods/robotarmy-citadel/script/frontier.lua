-- The city only adds chunks. Ruins keep their footprint; changing a foundry
-- to a hive does not expose a new edge. Preserve the discovery order of a
-- full c.order × NEIGHBOURS4 walk, including the RNG draw for every eligible
-- site, but only retain the best eight candidates for engine queries.
local U = require("script.util")
local frontier = {}
local LOOKS = 8

local function extend(c, edge, m)
  local index = edge.by_key
  for _, d in ipairs(U.NEIGHBOURS4) do
    local x, y = m.x + d[1], m.y + d[2]
    local k = U.key(x, y)
    if not c.modules[k] then
      local slot = index[k]
      if not slot then
        slot = {key = k, x = x, y = y, near = 0}
        edge.order[#edge.order + 1] = slot
        index[k] = slot
      end
      slot.near = slot.near + 1
    end
  end
end

local function get(c)
  if c.frontier then return c.frontier end
  local edge = {order = {}, by_key = {}}
  for _, k in ipairs(c.order) do extend(c, edge, c.modules[k]) end
  c.frontier = edge
  return edge
end

function frontier.added(c, m)
  c.blocked[m.key] = nil
  local edge = c.frontier
  if not edge then return end -- the first request also indexes old saves
  local old = edge.by_key[m.key]
  if old then
    edge.by_key[m.key] = nil
    for i, slot in ipairs(edge.order) do
      if slot == old then table.remove(edge.order, i); break end
    end
  end
  extend(c, edge, m)
end

local function insert(best, slot, score)
  local pos = #best + 1
  while pos > 1 do
    local prev = best[pos - 1]
    if prev.score > score or (prev.score == score and prev.key < slot.key) then break end
    pos = pos - 1
  end
  if pos > LOOKS then return end
  if #best == LOOKS then best[LOOKS] = nil end
  table.insert(best, pos, {key = slot.key, x = slot.x, y = slot.y, score = score})
end

function frontier.candidates(c, now)
  local best = {}
  local core = c.modules[c.core_key] or c.modules[c.order[1]]
  local relays = c.alive.relay or 0
  local tx, ty
  if relays > 0 and c.base and core then
    local dx, dy = c.base.x - (core.x * 32 + 16), c.base.y - (core.y * 32 + 16)
    local dist = math.sqrt(dx * dx + dy * dy)
    if dist > 0 then tx, ty = dx / dist, dy / dist end
  end
  for _, slot in ipairs(get(c).order) do
    if (c.blocked[slot.key] or 0) <= now then
      local score = 2 * slot.near + 1.5 * U.random(c)
      if tx then
        local ox, oy = slot.x - core.x, slot.y - core.y
        local length = math.sqrt(ox * ox + oy * oy)
        if length > 0 then score = score + 0.6 * relays * (ox * tx + oy * ty) / length end
      end
      insert(best, slot, score)
    end
  end
  return best
end

return frontier
