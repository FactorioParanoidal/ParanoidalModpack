-- Persistent so a save/join keeps the same priority order as the running game.
-- Each player and selection contributes only to its own 3x3 neighbourhood.
local Priority = {}

local function kind(row, key)
  if row.important[key] then return "important" end
  if row.nearby[key] then return "nearby" end
end

local function adjust(map, key, delta)
  local count = (map[key] or 0) + delta
  map[key] = count > 0 and count or nil
end

local function apply(cache, surface, cell, delta)
  local row = cache.surfaces[surface]
  if not row then
    row = { important = {}, nearby = {}, slots = {} }
    cache.surfaces[surface] = row
  end
  for x = cell.x - 1, cell.x + 1 do
    for y = cell.y - 1, cell.y + 1 do
      local key = Grid.cell_key(x, y)
      local old = kind(row, key)
      adjust(row.nearby, key, delta)
      if x == cell.x and y == cell.y then adjust(row.important, key, delta) end
      local new = kind(row, key)
      if old ~= new then
        if old then
          local list, slot = cache[old], row.slots[key]
          local last, n = list[#list], #list
          if slot ~= n then
            list[slot] = last
            cache.surfaces[last.surface].slots[last.key] = slot
          end
          list[n], row.slots[key] = nil, nil
        end
        if new then
          local list = cache[new]
          local slot = #list + 1
          list[slot], row.slots[key] = { surface = surface, key = key }, slot
        end
        cache.revision = cache.revision + 1
      end
    end
  end
  if not next(row.slots) then cache.surfaces[surface] = nil end
end

local function set(cache, slot, index, surface, cell)
  local anchors = cache[slot]
  local old = anchors[index]
  if old and old.surface == surface and old.cell.key == (cell and cell.key) then return end
  if old then apply(cache, old.surface, old.cell, -1) end
  if cell and surface then
    apply(cache, surface, cell, 1)
    anchors[index] = { surface = surface, cell = cell }
  else anchors[index] = nil end
end

function Priority.get()
  local cache = storage.cloud_priorities
  if cache then return cache end
  cache = { surfaces = {}, important = {}, nearby = {}, position = {}, selection = {}, revision = 0 }
  storage.cloud_priorities = cache
  for _, p in pairs(game.connected_players) do
    local i = p.index
    set(cache, "selection", i, storage.player_selection_surfaces[i], storage.player_selection_cells[i])
    set(cache, "position", i, storage.player_surfaces[i], storage.player_cells[i])
  end
  return cache
end

function Priority.set(slot, index, surface, cell)
  set(Priority.get(), slot, index, surface, cell)
end

function Priority.remove(index)
  local cache = storage.cloud_priorities
  if cache then
    set(cache, "selection", index)
    set(cache, "position", index)
  end
end

return Priority
