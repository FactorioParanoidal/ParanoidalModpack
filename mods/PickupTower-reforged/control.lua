-- Pickup tower: a passive provider chest with a hidden radar on top. The radar draws power and
-- finishes one sector scan per interval; on_sector_scanned moves ground items around the chest into it.
--
-- storage.towers[chest unit] = {chest, radar, radar_unit, tier, radius, x, y, surface_index}
-- storage.towers_by_surface[surface index][chest unit] = tower record
-- storage.by_radar[radar unit] = chest unit
-- storage.views[player index].by_unit[chest unit] = shared range render object while building
-- storage.hover[player index] = render object      -- range of the hovered tower
local S = require("shared")

local collect = require("pickup")
local TEXT_KINDS = 6        -- item kinds listed in the pickup text
local TEXT_REACH = 32       -- the text is shown to players within radius + this many tiles
local RANGE_COLOR = {r = 0.125, g = 0.05, b = 0.05, a = 0.05}

local ENTITY_TARGET = defines.target_type.entity

local TOWER, RADAR = {}, {}
local tower_filter, all_filter = {}, {}
for tier in ipairs(S.tiers) do
  TOWER[S.tower(tier)] = tier
  RADAR[S.radar(tier)] = tier
  tower_filter[#tower_filter + 1] = {filter = "name", name = S.tower(tier)}
  all_filter[#all_filter + 1] = {filter = "name", name = S.tower(tier)}
  all_filter[#all_filter + 1] = {filter = "name", name = S.radar(tier)}
end

-- Item types whose stacks carry data (grids, inventories, blueprints, tags): moved whole into an empty slot.
local DATA_TYPES = {
  ["armor"] = true, ["blueprint"] = true, ["blueprint-book"] = true, ["deconstruction-item"] = true,
  ["upgrade-item"] = true, ["item-with-inventory"] = true, ["item-with-entity-data"] = true,
  ["item-with-tags"] = true, ["selection-tool"] = true, ["copy-paste-tool"] = true, ["spidertron-remote"] = true,
}
local carries_data = setmetatable({}, {__index = function(t, name)
  local proto = prototypes.item[name]
  local v = proto ~= nil and (DATA_TYPES[proto.type] or proto.equipment_grid ~= nil) or false
  t[name] = v
  return v
end})

local show_cache = {}  -- player index -> per-user setting value
local function shows(player)
  local v = show_cache[player.index]
  if v == nil then
    v = player.mod_settings[S.show_setting].value
    show_cache[player.index] = v
  end
  return v
end

---------------------------------------------------------------------------------------------------
-- Range rectangles

local function draw_range(rec, players)
  local r = rec.radius
  return rendering.draw_rectangle{
    color = RANGE_COLOR, filled = true, draw_on_ground = true,
    left_top = {entity = rec.chest, offset = {-r, -r}},
    right_bottom = {entity = rec.chest, offset = {r, r}},
    surface = rec.chest.surface, players = players,
  }
end

local function add_viewer(rec, index)
  local obj = rec.range_view
  if obj and obj.valid then
    local players = rec.range_players
    players[#players + 1] = index
    obj.players = players
  else
    rec.range_players = {index}
    obj = draw_range(rec, rec.range_players)
    rec.range_view = obj
  end
  return obj
end

local function remove_viewer(rec, obj, index)
  if not rec or rec.range_view ~= obj then
    obj.destroy() -- Older saves have private rectangles.
    return
  end
  local players = rec.range_players
  if #players == 1 then
    rec.range_view, rec.range_players = nil, nil
    obj.destroy() -- An empty players list would make the object public.
  else
    for i = 1, #players do
      if players[i] == index then
        players[i] = players[#players]
        players[#players] = nil
        if obj.valid then obj.players = players end
        break
      end
    end
  end
end

local function hide_view(index)
  local view = storage.views[index]
  if not view then return end
  if view.by_unit then
    for unit, obj in pairs(view.by_unit) do remove_viewer(storage.towers[unit], obj, index) end
  else
    for _, obj in pairs(view) do obj.destroy() end
  end
  storage.views[index] = nil
end

local function hide_hover(index)
  local obj = storage.hover[index]
  if obj then
    obj.destroy()
    storage.hover[index] = nil
  end
end

local function index_tower(by_surface, unit, rec)
  local index = rec.chest.surface_index
  local bucket = by_surface[index]
  if not bucket then
    bucket = {}
    by_surface[index] = bucket
  end
  rec.surface_index = index
  bucket[unit] = rec
end

local function unindex_tower(rec)
  local by_surface, index = storage.towers_by_surface, rec.surface_index
  local bucket = by_surface and by_surface[index]
  if bucket and bucket[rec.chest_unit] == rec then
    bucket[rec.chest_unit] = nil
    if not next(bucket) then by_surface[index] = nil end
  end
end

local function surface_towers(index)
  local by_surface = storage.towers_by_surface
  if not by_surface then -- Same-version saves build the index on first use, without replacing radars.
    by_surface = {}
    for unit, rec in pairs(storage.towers) do
      if rec.chest.valid then index_tower(by_surface, unit, rec) end
    end
    storage.towers_by_surface = by_surface
  end
  return by_surface[index]
end

local function show_view(player)
  local index, force = player.index, player.force
  hide_view(index)
  local by_unit = {}
  local bucket = surface_towers(player.surface_index)
  if bucket then
    for unit, rec in pairs(bucket) do
      -- A silent teleport may precede the next sector event.
      if rec.chest.valid and rec.chest.surface_index == player.surface_index and rec.chest.force == force then
        by_unit[unit] = add_viewer(rec, index)
      end
    end
  end
  storage.views[index] = {by_unit = by_unit}
end

local function in_cursor(player)
  local stack = player.cursor_stack
  if stack and stack.valid_for_read then return TOWER[stack.name] ~= nil end
  local ghost = player.cursor_ghost
  if ghost then
    local name = ghost.name
    if type(name) ~= "string" then name = name.name end
    return TOWER[name] ~= nil
  end
  return false
end

---------------------------------------------------------------------------------------------------
-- Registry

local retry_radars
local retry_live = false

local function sync_retry()
  local want = storage.radar_retry and next(storage.radar_retry) ~= nil or false
  if want ~= retry_live then
    retry_live = want
    script.on_nth_tick(60, want and retry_radars or nil)
  end
end

local function remove_retry(rec)
  if storage.radar_retry then storage.radar_retry[rec.chest_unit] = nil end
  if storage.radar_retry_cursor == rec.chest_unit then storage.radar_retry_cursor = nil end
  sync_retry()
end

-- Rebind only this tower's shared rectangle. A render object belongs to its
-- original surface even when the chest it follows has been teleported.
local function sync_location(rec)
  local chest, unit = rec.chest, rec.chest_unit
  local surface, force = chest.surface_index, chest.force_index
  local moved = rec.surface_index ~= surface
  if not moved and rec.force_index == force then return end
  if moved then
    unindex_tower(rec)
    if storage.towers_by_surface then index_tower(storage.towers_by_surface, unit, rec) end
  end
  if moved or rec.force_index then rec.pickup_sweep = nil end
  rec.surface_index, rec.force_index = surface, force
  if rec.range_view then rec.range_view.destroy() end
  rec.range_view, rec.range_players = nil, nil
  for index, view in pairs(storage.views) do
    local player = game.get_player(index)
    if view.by_unit then
      local old = view.by_unit[unit]
      if old and old.valid then old.destroy() end
      view.by_unit[unit] = nil
      if player and player.connected and player.surface_index == surface and player.force_index == force then
        view.by_unit[unit] = add_viewer(rec, index)
      end
    elseif player and player.connected then
      show_view(player)
    end
  end
end

local function place_radar(rec)
  local chest = rec.chest
  sync_location(rec)
  local pos = chest.position
  rec.x, rec.y = pos.x, pos.y
  local radar = chest.surface.create_entity{
    name = S.radar(rec.tier), position = {pos.x, pos.y + 0.01}, force = chest.force,
    create_build_effect_smoke = false,
  }
  if not (radar and radar.valid) then
    rec.radar, rec.radar_unit = nil, nil
    storage.radar_retry = storage.radar_retry or {}
    storage.radar_retry[rec.chest_unit] = rec
    if not rec.radar_warned then
      log("Pickup Tower: radar creation failed for tower " .. rec.chest_unit .. "; retry scheduled")
      rec.radar_warned = true
    end
    sync_retry()
    return false
  end
  radar.destructible = false
  rec.radar, rec.radar_unit = radar, radar.unit_number
  rec.radar_position = radar.position
  rec.radar_warned = nil
  storage.by_radar[rec.radar_unit] = rec.chest_unit
  script.register_on_object_destroyed(radar)
  remove_retry(rec)
  return true
end

local function add_tower(chest)
  local unit = chest.unit_number
  if storage.towers[unit] then return end
  local tier = TOWER[chest.name]
  local rec = {
    chest = chest, chest_unit = unit, tier = tier,
    surface_index = chest.surface_index, force_index = chest.force_index,
    radius = S.tiers[tier].radius * chest.quality.range_multiplier,
  }
  storage.towers[unit] = rec
  if storage.towers_by_surface then index_tower(storage.towers_by_surface, unit, rec) end
  script.register_on_object_destroyed(chest)
  place_radar(rec)

  local force, surface = chest.force, chest.surface
  for index, view in pairs(storage.views) do
    local player = game.get_player(index)
    if player and player.connected and player.force == force and player.surface == surface then
      if view.by_unit then view.by_unit[unit] = add_viewer(rec, index)
      else show_view(player) end -- Upgrade a legacy view on demand.
    end
  end
end

local function drop_radar(rec)
  if rec.radar_unit then storage.by_radar[rec.radar_unit] = nil end
  if rec.radar and rec.radar.valid then rec.radar.destroy() end
  rec.radar, rec.radar_unit = nil, nil
end

local function remove_tower(unit)
  local rec = storage.towers[unit]
  if not rec then return end
  storage.towers[unit] = nil
  unindex_tower(rec)
  if rec.range_view then rec.range_view.destroy() end
  for _, view in pairs(storage.views) do
    local by_unit = view.by_unit
    local obj = by_unit and by_unit[unit]
    if obj then
      if obj ~= rec.range_view then obj.destroy() end
      by_unit[unit] = nil
    end
  end
  remove_retry(rec)
  drop_radar(rec)
end

-- Failure-only work: one pending tower per second, round-robin until it recovers.
retry_radars = function()
  local queue = storage.radar_retry
  if not queue then sync_retry(); return end
  local key = next(queue, storage.radar_retry_cursor)
  if not key then key = next(queue) end
  if key then
    storage.radar_retry_cursor = key
    local rec = queue[key]
    if storage.towers[key] ~= rec then
      remove_retry(rec)
    elseif not rec.chest.valid then
      remove_tower(key)
    else
      place_radar(rec)
    end
  end
  sync_retry()
end

local function follow_chest(rec, radar_moved)
  local chest, radar = rec.chest, rec.radar
  sync_location(rec)
  if not (radar and radar.valid) then return false end -- destruction callback or placement retry owns recovery
  local pos, actual, previous = chest.position, radar.position, rec.radar_position
  local other_surface, other_force = radar.surface_index ~= chest.surface_index, radar.force ~= chest.force
  if other_force then radar.force = chest.force end
  if other_surface or radar_moved or pos.x ~= rec.x or pos.y ~= rec.y
      or (previous and (actual.x ~= previous.x or actual.y ~= previous.y)) then
    rec.pickup_sweep = nil
    rec.x, rec.y = pos.x, pos.y
    if not radar.teleport({pos.x, pos.y + 0.01}, chest.surface, false, false) then
      drop_radar(rec)
      place_radar(rec)
      return false -- A replacement has not paid for a scan yet.
    end
    rec.radar_position = radar.position
    -- Even on the same surface the old location can have a different power
    -- supply. A movement notification only reconciles; a scan must stop here.
    return false
  elseif not previous then
    rec.radar_position = actual
  end
  -- A scan just paid for on another surface or by another owner is not a
  -- collection pass on the destination network.
  return not other_surface and not other_force
end

-- Full rebuild: every placed tower gets a fresh record and radar; stray radars are removed.
local function rebuild()
  for index in pairs(storage.views) do hide_view(index) end
  for index in pairs(storage.hover) do hide_hover(index) end
  storage.towers, storage.by_radar, storage.towers_by_surface = {}, {}, {}
  storage.radar_retry, storage.radar_retry_cursor = {}, nil
  sync_retry()
  local towers, radars = {}, {}
  for name in pairs(TOWER) do towers[#towers + 1] = name end
  for name in pairs(RADAR) do radars[#radars + 1] = name end
  for _, surface in pairs(game.surfaces) do
    for _, radar in pairs(surface.find_entities_filtered{name = radars}) do radar.destroy() end
    for _, chest in pairs(surface.find_entities_filtered{name = towers}) do add_tower(chest) end
  end
end

local function init_storage()
  storage.towers = storage.towers or {}
  storage.by_radar = storage.by_radar or {}
  storage.radar_retry = storage.radar_retry or {}
  storage.views = storage.views or {}
  storage.hover = storage.hover or {}
end

---------------------------------------------------------------------------------------------------
-- Pickup

local function announce(rec, pos, got, kinds, more)
  local players = rec.chest.force.connected_players
  if #players == 0 then return end
  local parts = {}
  for i = 1, kinds do
    local g = got[i]
    if g.quality == "normal" then
      parts[i] = "+" .. g.count .. " [item=" .. g.name .. "]"
    else
      parts[i] = "+" .. g.count .. " [item=" .. g.name .. ",quality=" .. g.quality .. "]"
    end
  end
  if more then parts[#parts + 1] = "…" end
  local text = table.concat(parts, " ")
  local surface = rec.chest.surface
  local reach = rec.radius + TEXT_REACH
  reach = reach * reach
  for _, player in pairs(players) do
    if player.surface == surface then
      local p = player.position
      local dx, dy = p.x - pos.x, p.y - pos.y
      if dx * dx + dy * dy <= reach then
        player.create_local_flying_text{text = text, position = pos, surface = surface}
      end
    end
  end
end

---------------------------------------------------------------------------------------------------
-- Events

local function on_built(e)
  local entity = e.entity or e.destination
  if entity and entity.valid and TOWER[entity.name] then add_tower(entity) end
end

local function on_removed(e)
  local entity = e.entity
  if entity and entity.valid then remove_tower(entity.unit_number) end
end

local function on_cloned(e)
  local entity = e.destination
  if not (entity and entity.valid) then return end
  if RADAR[entity.name] then
    if not storage.by_radar[entity.unit_number] then entity.destroy() end
  elseif TOWER[entity.name] then
    add_tower(entity)
  end
end

local function on_moved(entity)
  if not (entity and entity.valid) then return end
  local radar = RADAR[entity.name]
  local unit = entity.unit_number
  if radar then unit = storage.by_radar[unit] elseif not TOWER[entity.name] then return end
  local rec = unit and storage.towers[unit]
  if rec and rec.chest.valid and (not radar or rec.radar == entity) then follow_chest(rec, radar) end
end

local function on_destroyed(e)
  if e.type ~= ENTITY_TARGET then return end
  local id = e.useful_id
  if storage.towers[id] then
    remove_tower(id)
    return
  end
  local unit = storage.by_radar[id]
  if not unit then return end
  storage.by_radar[id] = nil
  local rec = storage.towers[unit]
  if rec and rec.radar_unit == id then
    rec.radar, rec.radar_unit = nil, nil
    if rec.chest.valid then place_radar(rec) else remove_tower(unit) end
  end
end

local function on_scanned(e)
  local radar = e.radar
  if not (radar and radar.valid) then return end
  local unit = storage.by_radar[radar.unit_number]
  local rec = unit and storage.towers[unit]
  if not rec then
    radar.destroy()
  elseif not rec.chest.valid then
    remove_tower(unit)
  elseif rec.radar == radar and follow_chest(rec) then
    collect(rec, carries_data, TEXT_KINDS, announce)
  end
end

local function update_hover(player)
  local index = player.index
  hide_hover(index)
  if not player.connected or storage.views[index] or not shows(player) then return end
  local selected = player.selected
  if not selected then return end
  local name = selected.name
  local unit
  if TOWER[name] then
    unit = selected.unit_number
  elseif RADAR[name] then
    unit = storage.by_radar[selected.unit_number]
  else
    return
  end
  local rec = unit and storage.towers[unit]
  if rec and rec.chest.valid and rec.chest.surface == player.surface then
    storage.hover[index] = draw_range(rec, {index})
  end
end

local function update_view(player, refresh)
  local index = player.index
  local view = storage.views[index]
  if player.connected and shows(player) and in_cursor(player) then
    if refresh or not view or not view.by_unit then
      hide_hover(index)
      show_view(player)
    end
  elseif view or refresh then
    hide_view(index)
    update_hover(player)
  end
end

local function on_cursor(e)
  local player = game.get_player(e.player_index)
  if player then update_view(player, false) end
end

local function on_selected(e)
  local player = game.get_player(e.player_index)
  if player then update_hover(player) end
end

local function refresh_player(e)
  local player = game.get_player(e.player_index)
  if player then update_view(player, true) end
end

local function clear_player(e)
  hide_view(e.player_index)
  hide_hover(e.player_index)
  show_cache[e.player_index] = nil
end

local function on_setting(e)
  if e.setting ~= S.show_setting or not e.player_index then return end
  show_cache[e.player_index] = nil
  refresh_player(e)
end

local function refresh_views()
  for _, player in pairs(game.connected_players) do update_view(player, true) end
end

local function rebuild_and_refresh()
  rebuild()
  refresh_views()
end

-- Even Pickier Dollies: the tower chest may be moved, the hidden radar may not.
local function dollies(blacklist)
  local api = remote.interfaces["PickerDollies"]
  if not api then return end
  if api.dolly_moved_entity_id then
    script.on_event(remote.call("PickerDollies", "dolly_moved_entity_id"), function(e) on_moved(e.moved_entity) end)
  end
  if blacklist and api.add_blacklist_name then
    for name in pairs(RADAR) do remote.call("PickerDollies", "add_blacklist_name", name) end
  end
end

for _, id in ipairs({"on_built_entity", "on_robot_built_entity", "script_raised_built", "script_raised_revive",
    "on_space_platform_built_entity"}) do
  script.on_event(defines.events[id], on_built, tower_filter)
end
for _, id in ipairs({"on_player_mined_entity", "on_robot_mined_entity", "on_space_platform_mined_entity",
    "on_entity_died", "script_raised_destroy"}) do
  script.on_event(defines.events[id], on_removed, tower_filter)
end
script.on_event(defines.events.on_entity_cloned, on_cloned, all_filter)
script.on_event(defines.events.script_raised_teleported, function(e) on_moved(e.entity) end, all_filter)
script.on_event(defines.events.on_object_destroyed, on_destroyed)
script.on_event(defines.events.on_sector_scanned, on_scanned, (function()
  local f = {}
  for name in pairs(RADAR) do f[#f + 1] = {filter = "name", name = name} end
  return f
end)())
script.on_event(defines.events.on_player_cursor_stack_changed, on_cursor)
script.on_event(defines.events.on_selected_entity_changed, on_selected)
script.on_event({defines.events.on_player_changed_surface, defines.events.on_player_changed_force,
    defines.events.on_player_joined_game}, refresh_player)
script.on_event({defines.events.on_player_left_game, defines.events.on_player_removed}, clear_player)
script.on_event(defines.events.on_runtime_mod_setting_changed, on_setting)
-- A force merge reassigns both entities in place. Keep energy, scan progress and sweeps.
script.on_event(defines.events.on_forces_merged, refresh_views)

script.on_init(function()
  init_storage()
  rebuild_and_refresh()
  dollies(true)
end)

script.on_load(function()
  dollies(false)
  sync_retry()
end)

script.on_configuration_changed(function()
  init_storage()
  rebuild_and_refresh()
  dollies(true)
end)
