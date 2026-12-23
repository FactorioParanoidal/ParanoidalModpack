local M = {}
local limit = settings.startup["bobmods-enemies-radarscanlimit"].value
if limit == 0 then limit = nil end
local tick
local function listen(active)
  script.on_event(defines.events.on_tick, active and tick or nil)
end
function M.load()
  local root = storage.bobmods
  local queue = root and root.ground_radar_table_checks
  listen(queue and #queue >= (root.ground_radar_head or 1))
end
function M.init(root)
  root.ground_radar_table = root.ground_radar_table or {}
  root.ground_radar_table_checks = root.ground_radar_table_checks or {}
  root.ground_radar_head = root.ground_radar_head or 1
  root.ground_radar_watches = root.ground_radar_watches or {}
  M.load()
end
function M.destroyed(id)
  local root = storage.bobmods
  local watched = root.ground_radar_watches
  if watched and watched[id] then
    watched[id], root.ground_radar_table[tostring(id)] = nil, nil
  end
end
-- A clear keeps the LuaSurface valid. Invalidate only its old strips, without
-- walking the FIFO or changing the tick on which any other strip is served.
script.on_event(defines.events.on_surface_cleared, function(event)
  local root = storage.bobmods
  local queue = root and root.ground_radar_table_checks
  if not queue or #queue < (root.ground_radar_head or 1) then return end
  local epochs = root.ground_radar_epochs or {}
  root.ground_radar_epochs = epochs
  local index = event.surface_index
  epochs[index] = (epochs[index] or 0) + 1
end)
script.on_event(defines.events.on_surface_deleted, function(event)
  local root = storage.bobmods
  if root and root.ground_radar_epochs then root.ground_radar_epochs[event.surface_index] = nil end
end)
local function queue_strip(event)
  local radar = event.radar
  if not (radar and radar.valid and radar.unit_number) then return end
  local root, id = storage.bobmods, radar.unit_number
  if not root.ground_radar_watches then M.init(root) end
  if not root.ground_radar_watches[id] then
    script.register_on_object_destroyed(radar)
    root.ground_radar_watches[id] = true
  end
  local range = radar.prototype.get_max_distance_of_nearby_sector_revealed(radar.quality)
  local width, key = range * 2 + 1, tostring(id)
  local row = root.ground_radar_table[key] or 1
  if row > width or row < 1 then row = 1 end
  local point = radar.position
  local x = (math.floor(point.x / 32) - range) * 32
  local y = (math.floor(point.y / 32) - range + row - 1) * 32
  local queue, surface = root.ground_radar_table_checks, radar.surface
  local epochs = root.ground_radar_epochs
  queue[#queue + 1] = {surface = surface, force = radar.force, epoch = epochs and epochs[surface.index],
    x1 = x - 1, x2 = x + width * 32 + 1, y1 = y - 1}
  root.ground_radar_table[key] = row < width and row + 1 or 1
  if #queue == root.ground_radar_head then listen(true) end
end
script.on_event(defines.events.on_sector_scanned, queue_strip, {{filter = "name", name = "bob-artifact-radar"}})
local function scan_strip(scan)
  local surface, force = scan.surface, scan.force
  -- Old name-only records have no reliable owner. Do not resolve a deleted
  -- force or surface to a new one with the same name.
  if not (surface and force and surface.valid and force.valid) then return end
  local epochs = storage.bobmods.ground_radar_epochs
  if scan.epoch ~= (epochs and epochs[surface.index]) then return end
  local items = surface.find_entities_filtered{
    area = {{scan.x1, scan.y1}, {scan.x2, scan.y1 + 33}}, type = "item-entity", limit = limit,
  }
  for _, item in ipairs(items) do
    if not force.valid then break end
    if item.valid then item.order_deconstruction(force) end
  end
end
-- False tombstones keep the saved array dense. Advance the head without
-- copying the tail on each tick, and compact only after consuming half.
tick = function()
  local root = storage.bobmods
  local queue, head = root.ground_radar_table_checks, root.ground_radar_head or 1
  local count = math.ceil((#queue - head + 1) / 10)
  for i = head, head + count - 1 do
    local scan = queue[i]
    queue[i] = false
    if scan then scan_strip(scan) end
  end
  head = head + count
  if head > #queue then
    root.ground_radar_table_checks, root.ground_radar_head = {}, 1
    root.ground_radar_epochs = nil
    listen(false)
  elseif head > 64 and head * 2 > #queue then
    local pending = {}
    for i = head, #queue do pending[#pending + 1] = queue[i] end
    root.ground_radar_table_checks, root.ground_radar_head = pending, 1
  else root.ground_radar_head = head end
end
return M
