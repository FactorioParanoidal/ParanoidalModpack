-- Pickup tower: a passive provider chest with a hidden radar on top. The radar draws power and
-- finishes one sector scan per interval; on_sector_scanned moves ground items around the chest into it.
--
-- storage.towers[chest unit] = {chest, radar, radar_unit, tier, radius, x, y, surface_index}
-- storage.towers_by_surface[surface index][chest unit] = tower record
-- storage.by_radar[radar unit] = chest unit
-- storage.views[player index].by_unit[chest unit] = shared range render object while building
-- storage.hover[player index] = render object      -- range of the hovered tower
-- storage.watching[player index] = true            -- recheck only visible tower statuses
local S = require("shared")

local pickup = require("pickup")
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

local maintain
local maintenance_live = false

local function sync_maintenance()
  local want = storage.towers and next(storage.towers) ~= nil or false
  if want ~= maintenance_live then
    maintenance_live = want
    script.on_nth_tick(60, want and maintain or nil)
  end
end

-- Cursors point to the NEXT record, including when a successful retry removes itself.
local function unlink(records, cursor, unit)
  if not (records and records[unit]) then return end
  if storage[cursor] == unit then storage[cursor] = next(records, unit) end
  records[unit] = nil
end

local function turn(records, cursor)
  local unit = storage[cursor]
  if not (unit and records[unit]) then unit = next(records) end
  if not unit then return end
  storage[cursor] = next(records, unit)
  return records[unit]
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
  local changed = moved or rec.force_index ~= nil
  if changed then rec.pickup_sweep = nil end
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
  for index, obj in pairs(storage.hover) do
    local player = game.get_player(index)
    if not obj.valid or not player or ((player.selected == chest or player.selected == rec.radar)
        and (player.surface_index ~= surface or player.force_index ~= force)) then hide_hover(index) end
  end
  return changed
end

local function aligned(rec, pos, surface, force)
  local radar = rec.radar
  if not (radar and radar.valid) or rec.x ~= pos.x or rec.y ~= pos.y
      or radar.surface_index ~= surface or radar.force_index ~= force then return false end
  local actual, previous = radar.position, rec.radar_position
  if previous then return actual.x == previous.x and actual.y == previous.y end
  -- Old records have no position snapshot. Allow one unit of map precision.
  return actual.x == pos.x and math.abs(actual.y - pos.y - 0.01) <= 1/256
end

local function bind_radar(rec, radar)
  radar.destructible = false
  rec.radar, rec.radar_unit = radar, radar.unit_number
  rec.radar_position = radar.position
  rec.radar_warned = nil
  storage.by_radar[rec.radar_unit] = rec.chest_unit
  script.register_on_object_destroyed(radar)
  unlink(storage.radar_retry, "radar_retry_cursor", rec.chest_unit)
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
    rec.radar, rec.radar_unit, rec.radar_position = nil, nil, nil
    storage.radar_retry = storage.radar_retry or {}
    storage.radar_retry[rec.chest_unit] = rec
    if not rec.radar_warned then
      log("Pickup Tower: radar creation failed for tower " .. rec.chest_unit .. "; retry scheduled")
      rec.radar_warned = true
    end
    return
  end
  bind_radar(rec, radar)
end

local function add_tower(chest, old)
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
  if old and old.chest == chest and old.tier == tier and aligned(old, chest.position, rec.surface_index, rec.force_index)
      and old.radar.name == S.radar(tier) and not storage.by_radar[old.radar.unit_number] then
    rec.x, rec.y = old.x, old.y
    if old.radius == rec.radius then rec.pickup_sweep = old.pickup_sweep end
    bind_radar(rec, old.radar)
  else
    place_radar(rec)
  end
  if not maintenance_live then sync_maintenance() end

  for index, view in pairs(storage.views) do
    local player = game.get_player(index)
    if player and player.connected and player.force_index == rec.force_index and player.surface_index == rec.surface_index then
      if view.by_unit then view.by_unit[unit] = add_viewer(rec, index)
      else show_view(player) end -- Upgrade a legacy view on demand.
    end
  end
end

local function drop_radar(rec)
  if rec.radar_unit then storage.by_radar[rec.radar_unit] = nil end
  if rec.radar and rec.radar.valid then rec.radar.destroy() end
  rec.radar, rec.radar_unit, rec.radar_position = nil, nil, nil
end

local function remove_tower(unit)
  local rec = storage.towers[unit]
  if not rec then return end
  unlink(storage.towers, "tower_cursor", unit)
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
  unlink(storage.radar_retry, "radar_retry_cursor", unit)
  drop_radar(rec)
  sync_maintenance()
end

local function follow_chest(rec)
  local chest = rec.chest
  local changed = sync_location(rec)
  if not changed and aligned(rec, chest.position, rec.surface_index, rec.force_index) then
    if not rec.radar_position then rec.radar_position = rec.radar.position end
    return true
  end
  rec.pickup_sweep = nil
  if not (storage.radar_retry and storage.radar_retry[rec.chest_unit]) then
    -- Progress is read-only. Recreate a displaced radar so the destination
    -- cannot spend a scan (or partial charge) from a different network.
    drop_radar(rec)
    place_radar(rec)
  end
  return false
end

-- Only init/configuration searches surfaces. Retain aligned pairs and their charge.
local function rebuild()
  for index in pairs(storage.views) do hide_view(index) end
  for index in pairs(storage.hover) do hide_hover(index) end
  local old = storage.towers
  storage.towers, storage.by_radar, storage.towers_by_surface = {}, {}, {}
  storage.radar_retry, storage.radar_retry_cursor, storage.tower_cursor = {}, nil, nil
  local names = {}
  for i, filter in ipairs(all_filter) do names[i] = filter.name end
  for _, surface in pairs(game.surfaces) do
    local radars = {}
    for _, entity in pairs(surface.find_entities_filtered{name = names}) do
      if TOWER[entity.name] then add_tower(entity, old[entity.unit_number])
      else radars[#radars + 1] = entity end
    end
    for _, radar in ipairs(radars) do
      if radar.valid and not storage.by_radar[radar.unit_number] then radar.destroy() end
    end
  end
  sync_maintenance()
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

local function pickup_text(got, kinds, more)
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
  return table.concat(parts, " ")
end

local function announce(rec, pos, got, kinds, more)
  local players = rec.chest.force.connected_players
  local text
  local reach = rec.radius + TEXT_REACH
  reach = reach * reach
  for _, player in pairs(players) do
    if player.surface_index == rec.surface_index then
      local p = player.position
      local dx, dy = p.x - pos.x, p.y - pos.y
      if dx * dx + dy * dy <= reach then
        text = text or pickup_text(got, kinds, more)
        player.create_local_flying_text{text = text, position = pos, surface = rec.chest.surface}
      end
    end
  end
end

---------------------------------------------------------------------------------------------------
-- Events

local function on_built(e)
  local entity = e.entity or e.destination
  if not (entity and entity.valid) then return end
  if TOWER[entity.name] then add_tower(entity)
  elseif RADAR[entity.name] and not storage.by_radar[entity.unit_number] then entity.destroy() end
end

local function on_removed(e)
  local entity = e.entity
  if entity and entity.valid then remove_tower(entity.unit_number) end
end

local function on_moved(entity)
  if not (entity and entity.valid) then return end
  local radar = RADAR[entity.name]
  local unit = entity.unit_number
  if radar then unit = storage.by_radar[unit] elseif not TOWER[entity.name] then return end
  local rec = unit and storage.towers[unit]
  if rec and rec.chest.valid and (not radar or rec.radar == entity) then follow_chest(rec)
  elseif not rec and not radar then add_tower(entity) end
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
    rec.inspected = e.tick
    pickup.collect(rec, carries_data, TEXT_KINDS, announce)
  end
end

local function inspect(entity)
  if not (entity and entity.valid) then return end
  local name = entity.name
  local rec
  if TOWER[name] then
    local unit = entity.unit_number
    if not storage.towers[unit] then add_tower(entity) end -- silent script build
    rec = storage.towers[unit]
  elseif RADAR[name] then
    rec = storage.towers[storage.by_radar[entity.unit_number]]
  end
  if not (rec and rec.chest.valid) then return end
  if rec.inspected ~= game.tick then
    rec.inspected = game.tick
    pickup.inspect(rec)
  end
  return rec
end

local function watch(index, entity)
  local rec = inspect(entity)
  if rec then
    storage.watching = storage.watching or {}
    storage.watching[index] = true
    return rec
  end
end

-- A silent teleport from an unpowered network cannot be detected by a scan.
-- Walk only the registry, at most 32 pairs and one failed placement per second.
maintain = function()
  local queue = storage.radar_retry
  local rec = queue and turn(queue, "radar_retry_cursor")
  if rec then
    if storage.towers[rec.chest_unit] ~= rec then unlink(queue, "radar_retry_cursor", rec.chest_unit)
    elseif not rec.chest.valid then remove_tower(rec.chest_unit)
    else place_radar(rec) end
  end
  local budget = math.min(32, math.ceil(table_size(storage.towers) / 30))
  for _ = 1, budget do
    local tower = turn(storage.towers, "tower_cursor")
    if not tower then break end
    if tower.chest.valid then follow_chest(tower) else remove_tower(tower.chest_unit) end
  end
  if not storage.watching then return end
  for index in pairs(storage.watching) do
    local player = game.get_player(index)
    local selected, opened
    if player and player.connected then
      selected = inspect(player.selected)
      if player.opened_gui_type == defines.gui_type.entity then opened = inspect(player.opened) end
    end
    if not (selected or opened) then storage.watching[index] = nil end
  end
end

local function update_hover(player)
  local index = player.index
  hide_hover(index)
  if not player.connected then return end
  local rec = watch(index, player.selected)
  if rec and not storage.views[index] and shows(player) and rec.chest.force == player.force
      and rec.chest.surface == player.surface then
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
  if storage.watching then storage.watching[e.player_index] = nil end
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
  script.on_event(defines.events[id], on_built, all_filter)
end
for _, id in ipairs({"on_player_mined_entity", "on_robot_mined_entity", "on_space_platform_mined_entity",
    "on_entity_died", "script_raised_destroy"}) do
  script.on_event(defines.events[id], on_removed, tower_filter)
end
script.on_event(defines.events.on_entity_cloned, on_built, all_filter)
script.on_event(defines.events.script_raised_teleported, function(e) on_moved(e.entity) end, all_filter)
script.on_event(defines.events.on_object_destroyed, on_destroyed)
script.on_event(defines.events.on_sector_scanned, on_scanned, (function()
  local f = {}
  for name in pairs(RADAR) do f[#f + 1] = {filter = "name", name = name} end
  return f
end)())
script.on_event(defines.events.on_player_cursor_stack_changed, on_cursor)
script.on_event(defines.events.on_selected_entity_changed, on_selected)
script.on_event(defines.events.on_gui_opened, function(e)
  if e.entity then watch(e.player_index, e.entity) end
end)
script.on_event({defines.events.on_player_changed_surface, defines.events.on_player_changed_force,
    defines.events.on_player_joined_game}, refresh_player)
script.on_event({defines.events.on_player_left_game, defines.events.on_player_removed}, clear_player)
script.on_event(defines.events.on_runtime_mod_setting_changed, on_setting)
-- A force merge reassigns both entities in place. Keep energy, scan progress and sweeps.
script.on_event(defines.events.on_forces_merged, function(e)
  for _, rec in pairs(storage.towers) do
    if rec.force_index == e.source_index then rec.force_index = e.destination.index end
  end
  refresh_views()
end)

script.on_load(function()
  dollies(false)
  sync_maintenance()
end)

local function configure()
  init_storage()
  rebuild_and_refresh()
  dollies(true)
end

script.on_init(configure)
script.on_configuration_changed(configure)
