local Viewport = require("scripts.viewport")
local Proximity = {}

Proximity.FullScanInterval = 5 * 60
Proximity.ContextPollInterval = 15
Proximity.DiscoveryChecksPerTick = 32
Proximity.CreatesPerTick = 2
Proximity.QueueChecksPerRefill = 32

-- Pure derived sets. A cache miss after load builds exactly the same priority order.
local important_by_surface, priority_cells, empty_priority_generation
function Proximity.invalidate_important_cells()
  important_by_surface, priority_cells, empty_priority_generation = nil, nil, nil
end

local function wake()
  storage.camera_discovery_next_tick = 0
  storage.camera_idle_slots, storage.camera_idle_deadline = 0, nil
end

local function init_cameras()
  storage.player_view_requests = {}
  storage.camera_discovery_player, storage.camera_update_player, storage.camera_poll_player = 1, 1, 1
  storage.sprite_priority_cursor = 1
  storage.player_scan_cells, storage.player_cell_neighbors = nil, nil -- obsolete derived arrays
  wake()
end

function Proximity.init_storage()
  storage.player_cells, storage.player_surfaces = {}, {}
  storage.player_selection_cells, storage.player_selection_surfaces = {}, {}
  init_cameras()
  Proximity.invalidate_important_cells()
end

function Proximity.ensure_camera_storage()
  if storage.camera_idle_slots ~= nil then return end
  -- A same-version load need not run configuration_changed. Keep ordered/cyclic progress
  -- from 9.6.0; only pre-camera saves need new cursors. Never mutate storage during on_load.
  if storage.player_view_requests then
    for _, v in pairs(storage.player_view_requests) do Viewport.adopt(v) end
    storage.player_scan_cells, storage.player_cell_neighbors = nil, nil
    wake()
  else init_cameras() end
  Proximity.invalidate_important_cells()
  Proximity.add_sprites_near_players()
end

function Proximity.remove_player_storage(i)
  storage.player_cells[i], storage.player_surfaces[i] = nil, nil
  storage.player_selection_cells[i], storage.player_selection_surfaces[i] = nil, nil
  if storage.player_view_requests then storage.player_view_requests[i] = nil end
  Proximity.invalidate_important_cells()
  if storage.camera_idle_slots ~= nil then wake() end
end

function Proximity.set_selections_for_player(player)
  local index = player.index
  local entity = player.connected and player.surface.pollutant_type
    and player.render_mode ~= defines.render_mode.chart and player.selected
  if entity and not entity.valid then entity = nil end
  local pos = entity and entity.position
  local surface = entity and entity.surface.index or nil
  local key = pos and Grid.key_from_map_position(pos) or nil
  local old = storage.player_selection_cells[index]
  if (old and old.key) ~= key or storage.player_selection_surfaces[index] ~= surface then
    storage.player_selection_cells[index] = pos and Grid.priority_cell(pos) or nil
    storage.player_selection_surfaces[index] = surface
    Proximity.invalidate_important_cells()
  end
end

function Proximity.add_sprites_near_player(player)
  Proximity.ensure_camera_storage()
  local index, surface = player.index, player.surface
  local active = player.connected and surface.pollutant_type and player.render_mode ~= defines.render_mode.chart
  local position = player.position -- current controller (not necessarily the character)
  local old = storage.player_cells[index]
  local key = active and Grid.key_from_map_position(position) or nil
  local surface_index = active and surface.index or nil
  if (old and old.key) ~= key or storage.player_surfaces[index] ~= surface_index then
    storage.player_cells[index] = active and Grid.priority_cell(position) or nil
    storage.player_surfaces[index] = surface_index
    Proximity.invalidate_important_cells()
  end
  Proximity.set_selections_for_player(player)
  local view = storage.player_view_requests[index]
  if not active then
    if view then storage.player_view_requests[index] = nil; wake() end
    return
  end
  if not view or view.surface ~= surface_index then
    view = { surface = surface_index }
    storage.player_view_requests[index] = view
  end
  local l, r, t, b = Viewport.bounds(player, position)
  if Viewport.move(view, l, r, t, b, game.tick) then wake() end
end

function Proximity.on_player_joined(player)
  Proximity.add_sprites_near_player(player)
  wake() -- connected roster changed, including a player joining in chart mode
end

function Proximity.add_sprites_near_players()
  for _, player in pairs(game.connected_players) do Proximity.add_sprites_near_player(player) end
end

function Proximity.add_sprites_near_player_if_moved(player)
  local old = storage.player_cells[player.index]
  if old and old.key == Grid.key_from_map_position(player.position)
      and storage.player_surfaces[player.index] == player.surface.index
      and player.render_mode ~= defines.render_mode.chart then return end
  Proximity.add_sprites_near_player(player)
end

-- No zoom/render-mode event exists in 2.1.24. Poll only one connected player.
function Proximity.poll_camera()
  Proximity.ensure_camera_storage()
  local players = game.connected_players
  if #players == 0 then return end
  local index = (storage.camera_poll_player - 1) % #players + 1
  local player = players[index]
  Proximity.add_sprites_near_player(player)
  storage.camera_poll_player = index % #players + 1
  return player
end

function Proximity.rescan_visible_area()
  Proximity.ensure_camera_storage()
  for _, view in pairs(storage.player_view_requests) do Viewport.rescan(view, game.tick) end
  wake()
end

-- Per invocation only: a negative result stops being evidence on the next event/tick.
local function player_view(player, repair)
  local v = storage.player_view_requests[player.index]
  if v and (player.render_mode == defines.render_mode.chart or player.surface.index ~= v.surface) then
    if repair then
      Proximity.add_sprites_near_player(player)
      return storage.player_view_requests[player.index], true
    end
    return nil
  end
  return v
end

local function current_view(players, slot, contexts, repair)
  local v = contexts[slot]
  if v ~= nil then return v end
  local fresh, changed = player_view(players[slot], repair)
  contexts[slot] = fresh or false
  return fresh, changed
end

local function first_visit(seen, surface, key)
  local row = seen[surface]
  if not row then row = {}; seen[surface] = row end
  if row[key] then return false end
  row[key] = true
  return row
end

local function discover(v, x, y, seen, tick)
  local index, key = v.surface, Grid.cell_key(x, y)
  local row = first_visit(seen, index, key)
  if not row then return false end
  local e = Sprite.lookup(index, key)
  if e then e.sprite.time_to_live = Sprite.OutOfBoundsSpriteTTL; return false end
  if row.surface == nil then
    local s = game.surfaces[index]
    row.surface = s and s.valid and s or false
  end
  if not row.surface then return false end
  local _, made = Sprite.create_if_polluted(row.surface, index, x, y, key, tick)
  return made
end

function Proximity.discover_sprites()
  Proximity.ensure_camera_storage()
  local tick = game.tick
  if tick < storage.camera_discovery_next_tick then return end
  local players = game.connected_players
  local count = #players
  if count == 0 then storage.camera_discovery_next_tick = tick + Proximity.FullScanInterval; return end
  local slot = (storage.camera_discovery_player - 1) % count + 1
  local seen, contexts, created = {}, {}, 0
  local idle, deadline = storage.camera_idle_slots, storage.camera_idle_deadline
  for _ = 1, Proximity.DiscoveryChecksPerTick do
    local v, changed = current_view(players, slot, contexts, true)
    if changed then idle, deadline = 0, nil end
    slot = slot % count + 1
    local x, y, serviced
    if v then x, y, serviced = Viewport.next_probe(v, tick, Proximity.FullScanInterval) end
    if serviced then
      idle, deadline = 0, nil
      if x and discover(v, x, y, seen, tick) then
        created = created + 1
        if created >= Proximity.CreatesPerTick then break end
      end
    else
      deadline = deadline or tick + Proximity.FullScanInterval
      if v then deadline = math.min(deadline, v.next_scan_tick) end
      idle = idle + 1
      if idle >= count then
        storage.camera_discovery_next_tick = deadline
        idle, deadline = 0, nil
        break
      end
    end
  end
  storage.camera_discovery_player = slot
  storage.camera_idle_slots, storage.camera_idle_deadline = idle, deadline
end

function Proximity.get_important_cells()
  if important_by_surface then return important_by_surface end
  important_by_surface = {}
  local function add(surface, cell)
    if not surface or not cell then return end
    local row = important_by_surface[surface]
    if not row then row = { important = {}, nearby = {} }; important_by_surface[surface] = row end
    if row.important[cell.key] then return end
    row.important[cell.key] = Sprite.bucket_key(cell.x, cell.y)
    for x = cell.x - 1, cell.x + 1 do
      for y = cell.y - 1, cell.y + 1 do row.nearby[Grid.cell_key(x, y)] = Sprite.bucket_key(x, y) end
    end
  end
  for _, player in pairs(game.connected_players) do
    local i = player.index
    add(storage.player_selection_surfaces[i], storage.player_selection_cells[i])
    add(storage.player_surfaces[i], storage.player_cells[i])
  end
  return important_by_surface
end

local function get_priority_cells()
  if priority_cells then return priority_cells end
  priority_cells = {}
  local important = Proximity.get_important_cells()
  local function append(surface, key, bucket)
    priority_cells[#priority_cells + 1] = { surface = surface, key = key, bucket = bucket }
  end
  for surface, row in pairs(important) do
    for key, bucket in pairs(row.important) do append(surface, key, bucket) end
  end
  for surface, row in pairs(important) do
    for key, bucket in pairs(row.nearby) do if not row.important[key] then append(surface, key, bucket) end end
  end
  return priority_cells
end

local function append_cached(queue, seen, index, key)
  if not first_visit(seen, index, key) then return end -- misses are reusable too, but only in this pass
  local e = Sprite.lookup(index, key)
  if e then queue[#queue + 1] = e end
end

function Proximity.get_sprites_near_players(queue)
  local players = game.connected_players
  local count = #players
  if count == 0 then return end
  local priority = get_priority_cells()
  local limit = math.min(80, Sprite.MaxUpdatesPerTick * 4)
  local seen
  if #priority > 0 then
    local slots = math.min(18, #priority, math.floor(limit / 3))
    local start = (storage.sprite_priority_cursor - 1) % #priority
    storage.sprite_priority_cursor = (start + slots) % #priority + 1
    if empty_priority_generation ~= storage.cloud_region_generation then
      local occupied = false
      for n = 0, slots - 1 do
        local p = priority[(start + n) % #priority + 1]
        if Sprite.bucket_occupied(p.surface, p.bucket) then
          occupied = true
          seen = seen or {}; append_cached(queue, seen, p.surface, p.key)
        end
      end
      if not occupied and slots == #priority then empty_priority_generation = storage.cloud_region_generation end
    end
  end
  local checks = Proximity.QueueChecksPerRefill
  if count == 1 then
    local v = player_view(players[1])
    storage.camera_update_player = 1
    if not v then return end
    local cursor = v.update_cursor
    if not Sprite.view_has_candidates(v) then v.update_cursor = (cursor + checks) % v.count; return end
    seen = seen or {}
    for _ = 1, checks do
      append_cached(queue, seen, v.surface, Grid.cell_key(v.left + cursor % v.width, v.top + math.floor(cursor / v.width)))
      cursor = (cursor + 1) % v.count
      if #queue >= limit then break end
    end
    v.update_cursor = cursor
    return
  end
  local slot = (storage.camera_update_player - 1) % count + 1
  local contexts, candidates, idle = {}, {}, 0
  for _ = 1, checks do
    local v = current_view(players, slot, contexts)
    if v then
      idle = 0
      local cursor = v.update_cursor
      v.update_cursor = (cursor + 1) % v.count
      if candidates[slot] == nil then candidates[slot] = Sprite.view_has_candidates(v) end
      if candidates[slot] then
        local key = Grid.cell_key(v.left + cursor % v.width, v.top + math.floor(cursor / v.width))
        seen = seen or {}; append_cached(queue, seen, v.surface, key)
      end
    else idle = idle + 1 end
    slot = slot % count + 1
    if #queue >= limit or idle == count then break end
  end
  storage.camera_update_player = slot
end

function Proximity.on_surface_deleted(surface_index)
  for index, view in pairs(storage.player_view_requests or {}) do
    if view.surface == surface_index then Proximity.remove_player_storage(index) end
  end
  for index, s in pairs(storage.player_selection_surfaces) do
    if s == surface_index then storage.player_selection_cells[index], storage.player_selection_surfaces[index] = nil, nil end
  end
  Proximity.invalidate_important_cells()
end

return Proximity
