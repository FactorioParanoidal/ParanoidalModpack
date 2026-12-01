-- Generated chunk count per rain surface (thunder rate), kept by both chunk lifetime events.
local R = require("scripts.registry")

local M = {}
R.chunks = M

function M.key(position)
  return position.x .. ":" .. position.y
end

local function membership(index)
  storage.chunk_seen = storage.chunk_seen or {}
  storage.chunk_counts = storage.chunk_counts or {}
  local seen = storage.chunk_seen[index]
  if seen then return seen end
  local surface = game.surfaces[index]
  if not surface then return nil end
  seen = {}
  local n = 0
  for chunk in surface.get_chunks() do
    if surface.is_chunk_generated(chunk) then
      seen[M.key(chunk)] = true
      n = n + 1
    end
  end
  storage.chunk_seen[index] = seen
  storage.chunk_counts[index] = n
  return seen
end

function M.reconcile()
  storage.chunk_counts = storage.chunk_counts or {}
  local keep = {}
  for _, index in ipairs(R.surfaces.rain_indices()) do
    keep[index] = true
    membership(index)
  end
  for index in pairs(storage.chunk_counts) do
    if not keep[index] then M.forget(index) end
  end
end

function M.on_chunk_generated(index, position)
  local seen = membership(index)
  if not seen then return end
  local key = M.key(position)
  if not seen[key] then
    seen[key] = true
    storage.chunk_counts[index] = storage.chunk_counts[index] + 1
  end
end

function M.on_chunk_deleted(index, positions)
  local seen = membership(index)
  if not seen then return end
  for _, position in ipairs(positions) do
    local key = M.key(position)
    if seen[key] then
      seen[key] = nil
      storage.chunk_counts[index] = storage.chunk_counts[index] - 1
    end
  end
end

function M.count(index)
  -- An older save can have a count but no membership yet; rebuild once.
  return membership(index) and storage.chunk_counts[index] or 0
end

function M.forget(index)
  if storage.chunk_counts then storage.chunk_counts[index] = nil end
  if storage.chunk_seen then storage.chunk_seen[index] = nil end
end

return M
