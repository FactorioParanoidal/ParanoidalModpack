local protos = require("__PipeVisualizer-Updated-reforged__.scripts.protos")
local core = require("__PipeVisualizer-Updated-reforged__.scripts.core")

local events = defines.events
local update_subscriptions, rebuild_views

-- Remote calls can arrive before our init, or in a burst while a viewer is
-- drawing. Invalidate the lookup immediately, but coalesce redraws for one tick.
local function lists_changed()
  protos.invalidate()
  if not storage.viewers or storage.reclassify then return end
  for _, V in pairs(storage.viewers) do
    if V.mode then
      storage.reclassify = true
      update_subscriptions()
      break
    end
  end
end

-- Remote interface (registered in the main chunk, so other mods can call it from their on_init).
-- The lists are kept in storage across configuration changes.
remote.add_interface("PipeVisualizer", {
  --- @param entity_names string[]
  blacklist = function(entity_names)
    if type(entity_names) ~= "table" then
      return
    end
    storage.blacklist = storage.blacklist or {}
    local changed = false
    for _, name in pairs(entity_names) do
      if type(name) == "string" and not storage.blacklist[name] then
        storage.blacklist[name] = true
        changed = true
      end
    end
    if changed then lists_changed() end
  end,
  --- @param entity_type string
  --- @param entity_name string
  pipelist_add = function(entity_type, entity_name)
    if type(entity_type) ~= "string" or type(entity_name) ~= "string" then
      return
    end
    storage.pipelist = storage.pipelist or {}
    storage.pipelist[entity_type] = storage.pipelist[entity_type] or {}
    if storage.pipelist[entity_type][entity_name] then return end
    storage.pipelist[entity_type][entity_name] = true
    lists_changed()
  end,
  --- @param entity_type string
  --- @param entity_name string
  complexlist_add = function(entity_type, entity_name)
    if type(entity_type) ~= "string" or type(entity_name) ~= "string" then
      return
    end
    storage.complexlist = storage.complexlist or {}
    storage.complexlist[entity_type] = storage.complexlist[entity_type] or {}
    if storage.complexlist[entity_type][entity_name] then return end
    storage.complexlist[entity_type][entity_name] = true
    lists_changed()
  end,
})

-- Settings ---------------------------------------------------------------------------------------

--- @type integer?
local entities_per_tick = nil

--- @param V PvViewer
--- @param player LuaPlayer
local function read_player_settings(V, player)
  local s = player.mod_settings
  V.show_map = s["pv-show-on-map"].value --[[@as boolean]]
  V.color_pumps = s["pv-color-pumps"].value --[[@as boolean]]
end

--- @param player LuaPlayer
--- @return PvViewer
local function viewer_of(player)
  local fresh = storage.viewers[player.index] == nil
  local V = core.viewer(player.index)
  if fresh then
    read_player_settings(V, player)
  end
  return V
end

-- Event subscriptions ----------------------------------------------------------------------------
-- Handlers are registered only while needed; the decision depends on storage alone, so on_load
-- restores exactly the same set.

local on_tick, on_selected, on_position, on_built, on_destroyed, on_rotated, on_teleported, on_chunks_deleted

local watch_type_filters = {}
for _, t in pairs(protos.fluid_type_list) do
  watch_type_filters[#watch_type_filters + 1] = { filter = "type", type = t }
end

local built_events = {
  events.on_built_entity,
  events.on_robot_built_entity,
  events.on_space_platform_built_entity,
  events.script_raised_built,
  events.script_raised_revive,
  events.on_entity_cloned,
}
local destroyed_events = {
  events.on_player_mined_entity,
  events.on_robot_mined_entity,
  events.on_space_platform_mined_entity,
  events.on_entity_died,
  events.script_raised_destroy,
}
local rotated_events = { events.on_player_rotated_entity, events.on_player_flipped_entity }

local registered = { tick = false, selected = false, position = false, watch = false }

update_subscriptions = function()
  local tick = not storage.paired_lines or storage.reclassify == true or storage.pending ~= nil or next(storage.active or {}) ~= nil
  local selected, position, watch = false, false, false
  for _, V in pairs(storage.viewers or {}) do
    if V.mouseover and not V.offline then
      selected = true
    end
    if V.overlay then
      position = true
    end
    if V.mode then
      watch = true
    end
    if selected and position and watch then break end
  end
  if tick ~= registered.tick then
    registered.tick = tick
    script.on_event(events.on_tick, tick and on_tick or nil)
  end
  if selected ~= registered.selected then
    registered.selected = selected
    script.on_event(events.on_selected_entity_changed, selected and on_selected or nil)
  end
  if position ~= registered.position then
    registered.position = position
    script.on_event(events.on_player_changed_position, position and on_position or nil)
  end
  if watch ~= registered.watch and #watch_type_filters > 0 then
    registered.watch = watch
    for _, ev in pairs(built_events) do
      if watch then
        script.on_event(ev, on_built, watch_type_filters)
      else
        script.on_event(ev, nil)
      end
    end
    for _, ev in pairs(destroyed_events) do
      if watch then
        script.on_event(ev, on_destroyed, watch_type_filters)
      else
        script.on_event(ev, nil)
      end
    end
    for _, ev in pairs(rotated_events) do
      script.on_event(ev, watch and on_rotated or nil)
    end
    script.on_event(events.on_blueprint_settings_pasted, watch and on_rotated or nil)
    script.on_event(events.on_pre_chunk_deleted, watch and on_chunks_deleted or nil)
    if watch then
      script.on_event(events.script_raised_teleported, on_teleported, watch_type_filters)
    else
      script.on_event(events.script_raised_teleported, nil)
    end
  end
end

core.set_notify(update_subscriptions)

-- World changes ----------------------------------------------------------------------------------

--- Queues an entity for a refresh on the next tick, after the engine has rebuilt fluid segments.
--- @param entity LuaEntity
--- @param expand boolean Also refresh its connected neighbours.
local function queue_refresh(entity, expand)
  if not (entity and entity.valid) then return end
  local unit = entity.unit_number
  if not unit then
    return
  end
  local pending = storage.pending
  if not pending then
    pending = { due = game.tick + 1, list = {}, units = {}, expand = {} }
    storage.pending = pending
    update_subscriptions()
  end
  if not pending.units[unit] then
    pending.units[unit] = true
    pending.last = (pending.last or #pending.list) + 1
    -- Keep the unit by queue position: a mined seed no longer exposes unit_number.
    pending.list[pending.last], pending[pending.last] = entity, unit
  end
  if expand then
    pending.expand[unit] = true
  end
end

--- @param entity LuaEntity
--- @param out LuaEntity[]
local function connected_neighbours(entity, out)
  -- Factorio 2.1: LuaEntity::fluidbox was removed; fluid storages are read on the entity and
  -- PipeConnection::target is the connected entity
  for i = 1, entity.fluids_count do
    local conns = entity.get_fluid_box_pipe_connections(i) or {}
    for c = 1, #conns do
      local target = conns[c].target
      if target and target.valid then
        out[#out + 1] = target
      end
    end
  end
end

local function run_refresh(pending)
  local viewers = storage.viewers
  local first, count = nil, 0
  for _, V in pairs(viewers) do
    if V.mode then
      first = first or V
      count = count + 1
      if count == 2 then break end
    end
  end
  if not first then return end

  local list, neighbours = pending.list, {}
  for i = 1, #list do
    local entity = list[i]
    if entity.valid and pending.expand[entity.unit_number] then
      -- Expand before grouping: linked pipes can lead to another surface.
      connected_neighbours(entity, neighbours)
      for j = 1, #neighbours do
        local neighbour = neighbours[j]
        neighbours[j] = nil
        local unit = neighbour.unit_number
        if unit and not pending.units[unit] then
          pending.units[unit] = true
          list[#list + 1] = neighbour
        end
      end
    end
  end

  if count == 1 then
    -- One viewer needs no partition or copied queue.
    local O = first.overlay
    for i = 1, #list do
      local entity = list[i]
      if entity.valid and protos.info(entity.name) then
        if not O then
          core.refresh_systems(first, entity)
        elseif entity.surface_index == O.surface and entity.force_index == O.force then
          core.refresh_overlay(first, entity, core.chunk_at(entity.position))
        end
      end
    end
    return
  end

  local by_surface, overlay_batches = {}, {}
  local system_count = 0
  for index, V in pairs(viewers) do
    if V.mode == "systems" then
      system_count = system_count + 1
    elseif V.overlay then
      local O = V.overlay
      local by_force = by_surface[O.surface]
      if not by_force then by_force = {}; by_surface[O.surface] = by_force end
      local batch = by_force[O.force]
      if not batch then batch = { entities = {}, chunks = {} }; by_force[O.force] = batch end
      overlay_batches[index] = batch
    end
  end
  local systems = system_count > 0 and {} or nil
  local has_overlays = next(by_surface) ~= nil
  for i = 1, #list do
    local entity = list[i]
    if entity.valid and protos.info(entity.name) then
      if systems then systems[#systems + 1] = entity end
      if has_overlays then
        local by_force = by_surface[entity.surface_index]
        local batch = by_force and by_force[entity.force_index]
        if batch then
          local j = #batch.entities + 1
          batch.entities[j], batch.chunks[j] = entity, core.chunk_at(entity.position)
        end
      end
    end
  end

  -- Keep viewer order and the order within each batch. The draw-only pass shares live segment
  -- lookups across system viewers; overlay viewers never need those lookups here.
  local get_segments
  if system_count > 1 then
    local by_unit = {}
    get_segments = function(entity, unit)
      local entry = by_unit[unit]
      if not entry then
        entry = {{}, {}}
        core.collect_segments(entity, entry[1], entry[2])
        by_unit[unit] = entry
      end
      return entry[1], entry[2]
    end
  end
  for index, V in pairs(viewers) do
    if V.mode == "systems" then
      for i = 1, #systems do core.refresh_systems(V, systems[i], get_segments) end
    else
      local batch = overlay_batches[index]
      if batch then
        for i = 1, #batch.entities do core.refresh_overlay(V, batch.entities[i], batch.chunks[i]) end
      end
    end
  end
end

on_built = function(e)
  local entity = e.entity or e.destination
  if registered.watch and entity and entity.valid and protos.fluid_names[entity.name] then
    queue_refresh(entity, true)
  end
end

on_destroyed = function(e)
  local entity = e.entity
  if not (entity and entity.valid and protos.fluid_names[entity.name]) then
    return
  end
  local unit = entity.unit_number
  if not unit or not registered.watch then
    return
  end
  for _, V in pairs(storage.viewers) do
    if V.mode then
      core.previous_pipe_neighbours(V, unit, queue_refresh)
      core.forget(V, unit)
    end
  end
  local neighbours = {}
  connected_neighbours(entity, neighbours)
  for i = 1, #neighbours do
    queue_refresh(neighbours[i], false)
  end
end

on_rotated = function(e)
  local entity = e.entity
  if not (registered.watch and entity and entity.valid and protos.fluid_names[entity.name]) then
    return
  end
  queue_refresh(entity, true)
  -- Old underground partners need not be adjacent or still connected after this rotation.
  for _, V in pairs(storage.viewers) do
    core.previous_pipe_neighbours(V, entity.unit_number, queue_refresh)
  end
  -- Former above-ground neighbours are adjacent to the entity.
  local box = entity.selection_box
  local nearby = entity.surface.find_entities_filtered({
    area = {
      { box.left_top.x - 1, box.left_top.y - 1 },
      { box.right_bottom.x + 1, box.right_bottom.y + 1 },
    },
    name = protos.fluid_name_list,
  })
  for i = 1, #nearby do
    queue_refresh(nearby[i], false)
  end
end

on_teleported = function(e)
  local entity = e.entity
  if not (entity and entity.valid and protos.fluid_names[entity.name]) then return end
  local unit = entity.unit_number
  if not unit then return end
  local old_surface = game.get_surface(e.old_surface_index)
  local old = e.old_position
  if old_surface and old then
    local box, pos = entity.selection_box, entity.position
    local dx, dy = old.x - pos.x, old.y - pos.y
    local neighbours = old_surface.find_entities_filtered{
      area = {{box.left_top.x + dx - 1, box.left_top.y + dy - 1},
              {box.right_bottom.x + dx + 1, box.right_bottom.y + dy + 1}}, name = protos.fluid_name_list,
    }
    for _, neighbour in ipairs(neighbours) do queue_refresh(neighbour, false) end
  end
  for _, V in pairs(storage.viewers) do
    if V.overlay then
      core.previous_pipe_neighbours(V, unit, queue_refresh)
      core.forget(V, unit)
    end
  end
  on_rotated(e)
end

on_chunks_deleted = function(e)
  local removed = {}
  for _, pos in pairs(e.positions) do
    removed[core.chunk_at{x = pos.x * 32, y = pos.y * 32}] = true
  end
  for _, V in pairs(storage.viewers) do
    if V.mode then
      local lost = {}
      for unit, rec in pairs(V.entities) do
        if rec.surface == e.surface_index and (not rec.entity.valid or removed[core.chunk_at(rec.entity.position)]) then
          lost[#lost + 1] = unit
        end
      end
      for _, unit in ipairs(lost) do
        core.previous_pipe_neighbours(V, unit, queue_refresh)
        local rec = V.entities[unit]
        if rec and rec.entity.valid then
          local neighbours = {}
          connected_neighbours(rec.entity, neighbours)
          for _, other in ipairs(neighbours) do
            if other.surface_index ~= e.surface_index or not removed[core.chunk_at(other.position)] then queue_refresh(other, false) end
          end
        end
        core.forget(V, unit)
      end
    end
  end
end

-- Refresh seeds have a separate allowance; a large blueprint must not turn a
-- single next-tick refresh into a pass over every changed pipe for every viewer.
local function take_refresh(pending, limit, tick)
  local first = pending.first or 1
  local last = pending.last or #pending.list
  if first == 1 and last <= limit then storage.pending = nil; return pending end
  local batch = {list = {}, units = {}, expand = {}}
  local through = math.min(last, first + limit - 1)
  for i = first, through do
    local entity, unit = pending.list[i], pending[i]
    pending.list[i], pending[i] = nil, nil
    if entity and entity.valid then
      unit = unit or entity.unit_number -- pending before the unit index was added
      batch.list[#batch.list + 1] = entity
      batch.units[unit], batch.expand[unit] = true, pending.expand[unit]
    end
    if unit then pending.units[unit], pending.expand[unit] = nil, nil end
  end
  if through >= last then storage.pending = nil
  else pending.first, pending.last, pending.due = through + 1, last, tick + 1 end
  return batch
end

local function share_work(active, count, limit)
  local order = {}
  for index in pairs(active) do order[#order + 1] = index end
  table.sort(order)
  local first, previous = 1, storage.pv_last_viewer or 0
  for i, index in ipairs(order) do if index > previous then first = i; break end end
  local whole, extra = math.floor(limit / count), limit % count
  for offset = 0, count - 1 do
    local allowance = whole + (offset < extra and 1 or 0)
    if allowance == 0 then break end
    local index = order[(first + offset - 1) % count + 1]
    if offset < extra or extra == 0 then storage.pv_last_viewer = index end
    local V = storage.viewers[index]
    if not V or not core.work(V, allowance) then active[index] = nil end
  end
end

on_tick = function(e)
  if not storage.paired_lines then
    storage.paired_lines = true
    for _, V in pairs(storage.viewers) do core.upgrade_line_owners(V) end
  end
  if storage.reclassify then
    storage.reclassify = nil
    rebuild_views()
  end
  entities_per_tick = entities_per_tick or settings.global["pv-entities-per-tick"].value
  local pending = storage.pending
  if pending and e.tick >= pending.due then
    run_refresh(take_refresh(pending, entities_per_tick * 8, e.tick))
  end
  local active = storage.active
  local count = table_size(active)
  if count == 1 then
    local index = next(active)
    local V = storage.viewers[index]
    storage.pv_last_viewer = index
    if not V or not core.work(V, entities_per_tick) then active[index] = nil end
  elseif count > 1 then
    share_work(active, count, entities_per_tick)
  end
  if not storage.pending and not next(active) then
    update_subscriptions()
  end
end

-- Overlay ----------------------------------------------------------------------------------------

local BASE_OVERLAY_SIZE = 225 -- Tiles visible at the widest zoom, plus a margin.

--- @param V PvViewer
--- @param player LuaPlayer
local function open_overlay(V, player)
  local s = player.mod_settings
  local scale = math.min(math.max(s["pv-overlay-scale"].value --[[@as number]], 1), 8)
  if s["pv-allow-ultrawide"].value then
    scale = scale * 2
  end
  local size = BASE_OVERLAY_SIZE * scale
  local resolution = player.display_resolution
  local divisor = math.max(1, resolution.width, resolution.height) / size
  local w = math.ceil(resolution.width / divisor / 64) * 64 + 32
  local h = math.ceil(resolution.height / divisor / 64) * 64 + 32
  core.overlay_open(
    V,
    player.surface,
    player.position,
    w,
    h,
    player.force_index,
    s["pv-overlay-opacity"].value --[[@as number]]
  )
  player.set_shortcut_toggled("pv-toggle-overlay", true)
end

--- @param V PvViewer
--- @param player LuaPlayer
local function close_overlay(V, player)
  core.clear_all(V)
  player.set_shortcut_toggled("pv-toggle-overlay", false)
end

--- @param e EventData.CustomInputEvent|EventData.on_lua_shortcut
local function on_toggle_overlay(e)
  local player = game.get_player(e.player_index)
  if not player then
    return
  end
  local V = storage.viewers[player.index]
  -- Cursor arbitration is an opening guard. Neither a belt nor a blueprint
  -- should trap an existing overlay, including a record from the library.
  if V and V.overlay then close_overlay(V, player); return end
  if e.in_gui then return end
  local entity = player.selected
  if entity and entity.valid and entity.prototype.belt_speed and script.active_mods["belt-visualizer"] then return end
  local cursor, record = player.cursor_stack, player.cursor_record
  if player.is_cursor_blueprint() or (cursor and cursor.valid_for_read and cursor.is_blueprint_book)
      or (record and record.valid and record.type == "blueprint-book") then return end
  open_overlay(viewer_of(player), player)
end

on_position = function(e)
  local V = storage.viewers[e.player_index]
  if not (V and V.overlay) then
    return
  end
  local player = game.get_player(e.player_index)
  if not player then
    return
  end
  if player.surface_index ~= V.overlay.surface or player.force_index ~= V.overlay.force
      or not V.overlay.background.valid or (V.overlay.map_background and not V.overlay.map_background.valid) then
    open_overlay(V, player)
  else
    core.overlay_move(V, player.position)
  end
end

--- Reopens an active overlay (new size, surface, colours or settings).
--- @param player_index uint
local function reopen_overlay(player_index)
  local V = storage.viewers[player_index]
  if not (V and V.overlay) then return end
  local player = game.get_player(player_index)
  if player then
    open_overlay(V, player)
  end
end

rebuild_views = function()
  for index, V in pairs(storage.viewers) do
    if V.overlay then reopen_overlay(index)
    elseif V.mode == "systems" then core.rebuild_systems(V) end
  end
end

-- Systems and mouse-over -------------------------------------------------------------------------

--- @param e EventData.CustomInputEvent
local function on_visualize_selected(e)
  if e.in_gui then return end
  local player = game.get_player(e.player_index)
  if not player then
    return
  end
  core.toggle_selected(viewer_of(player), player.selected)
end

on_selected = function(e)
  local V = storage.viewers[e.player_index]
  if not (V and V.mouseover) or V.mode == "overlay" then
    return
  end
  local player = game.get_player(e.player_index)
  if player then
    core.hover(V, player.selected)
  end
end

--- @param e EventData.CustomInputEvent|EventData.on_lua_shortcut
local function on_toggle_mouseover(e)
  local player = game.get_player(e.player_index)
  if not player then
    return
  end
  local V = viewer_of(player)
  V.mouseover = not V.mouseover
  player.set_shortcut_toggled("pv-toggle-mouseover", V.mouseover)
  if e.input_name then
    player.create_local_flying_text({
      text = { V.mouseover and "message.pv-mouseover-enabled" or "message.pv-mouseover-disabled" },
      create_at_cursor = true,
    })
  end
  if V.mode == "systems" then core.clear_hovered(V) end
  if V.mouseover and not V.overlay then core.hover(V, player.selected) end
  update_subscriptions()
end

--- @param e EventData.CustomInputEvent
local function on_color_mode(e)
  local player = game.get_player(e.player_index)
  if not player then
    return
  end
  local V = viewer_of(player)
  V.by_system = not V.by_system
  player.create_local_flying_text({
    text = { V.by_system and "message.pv-color-by-system" or "message.pv-color-by-fluid" },
    create_at_cursor = true,
  })
  if V.overlay then
    open_overlay(V, player)
  else
    core.rebuild_systems(V)
  end
end

--- @param e EventData.on_lua_shortcut
local function on_lua_shortcut(e)
  local name = e.prototype_name
  if name == "pv-toggle-overlay" then
    on_toggle_overlay(e)
  elseif name == "pv-toggle-mouseover" then
    on_toggle_mouseover(e)
  end
end

-- Players, surfaces, settings --------------------------------------------------------------------

local overlay_settings = { ["pv-overlay-opacity"] = true, ["pv-overlay-scale"] = true, ["pv-allow-ultrawide"] = true }
local drawing_settings = { ["pv-show-on-map"] = true, ["pv-color-pumps"] = true }

--- @param e EventData.on_runtime_mod_setting_changed
local function on_setting_changed(e)
  local name = e.setting
  if name == "pv-entities-per-tick" then
    entities_per_tick = nil
    return
  end
  if not (overlay_settings[name] or drawing_settings[name]) or not e.player_index then
    return
  end
  local V = storage.viewers[e.player_index]
  if not V or not (V.overlay or drawing_settings[name]) then return end
  local player = game.get_player(e.player_index)
  if not player then return end
  if drawing_settings[name] then
    read_player_settings(V, player)
    if V.overlay then
      open_overlay(V, player)
    else
      core.rebuild_systems(V)
    end
  elseif V.overlay then
    open_overlay(V, player)
  end
end

--- @param e EventData.on_player_display_resolution_changed|EventData.on_player_changed_surface
local function on_player_view_changed(e)
  local V = storage.viewers[e.player_index]
  if not V then return end
  if V.overlay then reopen_overlay(e.player_index)
  elseif e.name == events.on_player_changed_force then
    core.clear_all(V)
    V.resume_pins = nil
  elseif e.name == events.on_player_changed_surface and V.mode == "systems" then
    core.clear_hovered(V)
  end
end

local function suspend_view(e)
  local V = storage.viewers[e.player_index]
  if not V then return end
  V.offline = true
  V.resume_overlay = V.overlay ~= nil
  V.resume_pins = core.capture_pins(V, false)
  core.clear_all(V)
end

local function resume_view(e)
  local V = storage.viewers[e.player_index]
  local player = V and game.get_player(e.player_index)
  if not (player and V.offline) then return end
  V.offline = nil
  read_player_settings(V, player)
  if V.resume_overlay then
    open_overlay(V, player)
  else
    core.restore_pins(V, V.resume_pins or {})
    if V.mouseover then core.hover(V, player.selected) end
  end
  V.resume_overlay, V.resume_pins = nil, nil
  update_subscriptions()
end

--- @param e EventData.on_player_removed
local function on_player_removed(e)
  local V = storage.viewers[e.player_index]
  if V then
    core.clear_all(V)
    storage.viewers[e.player_index] = nil
    storage.active[e.player_index] = nil
    update_subscriptions()
  end
end

--- @param e EventData.on_surface_deleted
local function on_surface_deleted(e)
  for index, V in pairs(storage.viewers) do
    local had_overlay = V.overlay ~= nil
    core.drop_surface(V, e.surface_index)
    if had_overlay and not V.overlay then
      local player = game.get_player(index)
      if player then
        player.set_shortcut_toggled("pv-toggle-overlay", false)
      end
    end
  end
  update_subscriptions()
end

-- Lifecycle --------------------------------------------------------------------------------------

local function reset_shortcuts()
  for _, player in pairs(game.players) do
    local V = storage.viewers[player.index]
    player.set_shortcut_toggled("pv-toggle-overlay", false)
    player.set_shortcut_toggled("pv-toggle-mouseover", V ~= nil and V.mouseover)
  end
end

script.on_init(function()
  core.init()
  storage.paired_lines = true
  reset_shortcuts()
  update_subscriptions()
end)

script.on_load(function()
  update_subscriptions()
end)

script.on_configuration_changed(function()
  -- Drawings of an older version are dropped; per-player toggles and the remote lists stay.
  core.init()
  storage.paired_lines = true
  protos.invalidate()
  rendering.clear(script.mod_name)
  for index, V in pairs(storage.viewers) do
    core.forget_all(V)
    local player = game.get_player(index)
    if player then
      read_player_settings(V, player)
    else
      storage.viewers[index] = nil
    end
  end
  storage.active = {}
  storage.pending, storage.reclassify, storage.pv_last_viewer = nil, nil, nil
  entities_per_tick = nil
  reset_shortcuts()
  update_subscriptions()
end)

script.on_event("pv-visualize-selected", on_visualize_selected)
script.on_event("pv-toggle-overlay", on_toggle_overlay)
script.on_event("pv-toggle-mouseover", on_toggle_mouseover)
script.on_event("pv-color-by-fluid-system", on_color_mode)
script.on_event(events.on_lua_shortcut, on_lua_shortcut)
script.on_event(events.on_runtime_mod_setting_changed, on_setting_changed)
script.on_event(events.on_player_display_resolution_changed, on_player_view_changed)
script.on_event(events.on_player_changed_surface, on_player_view_changed)
script.on_event(events.on_player_changed_force, on_player_view_changed)
script.on_event(events.on_forces_merged, function()
  for index, V in pairs(storage.viewers) do
    if V.overlay then
      local player = game.get_player(index)
      if player and player.force_index ~= V.overlay.force then open_overlay(V, player) end
    end
  end
end)
script.on_event(events.on_player_left_game, suspend_view)
script.on_event(events.on_player_joined_game, resume_view)
script.on_event(events.on_player_removed, on_player_removed)
script.on_event({events.on_surface_deleted, events.on_surface_cleared}, on_surface_deleted)
