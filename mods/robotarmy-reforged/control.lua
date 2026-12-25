-- Robot Army: control stage entry point. Event wiring and lifecycle only;
-- the logic lives in script/*.lua.
local shared = require("lib.shared")
local config = require("script.config")
local cache = require("script.settings_cache")
local state = require("script.state")
local Squad = require("script.squad")
local ai = require("script.ai")
local spawners = require("script.spawners")
local queue = require("script.deployments")
local custody = require("script.custody")
local circuit = require("script.circuit")
local tools = require("script.tools")
local qrf = require("script.qrf")
local gui = require("script.gui")
local compat = require("script.compat")
local droids = require("script.droids")
local ranks = require("script.ranks")
local pods = require("script.pods")
local territory = require("script.territory")

local B = shared.buildings
local is_droid = droids.is_droid
local POD = shared.pod.entity

local BUILDING_KIND = {
  [B.assembler] = "assemblers",
  [B.station] = "stations",
  [B.counter] = "counters",
  [B.loot] = "loot",
}
local SINGLE_FIELD = {loot = "loot_chest"}

------------------------------------------------------------------------------------------
-- Buildings

--- Only one loot chest per force: return the extra one to its builder.
local function refuse(entity, event)
  local force = entity.force
  force.print({"robotarmy-message.only-one", entity.localised_name})
  local payment = event.stack
  local consumed = event.consumed_items
  if consumed and consumed.valid then
    payment = consumed.find_item_stack{name = entity.name, quality = entity.quality.name}
  end
  -- A clone or an unpaid placement is not evidence that a chest item was spent.
  local stack
  if payment and payment.valid and payment.valid_for_read and payment.name == entity.name then
    stack = {name = payment.name, count = 1, quality = payment.quality.name, health = payment.health}
  end
  local surface = entity.surface
  local origin = {position = entity.position, force_index = force.index, surface_index = surface.index,
    unit_number = entity.unit_number, player_index = event.player_index}
  local player = event.player_index and game.get_player(event.player_index)
  if not entity.destroy() or not stack then return end
  if not (player and player.valid and player.force == force and player.insert(stack) == 1) then
    custody.spill(surface, origin, stack)
  end
end

--- Registers a building of the mod. `event` is nil during a rescan.
local function register_building(entity, kind, event)
  local number = entity.unit_number
  if not number then return end
  if storage.structures[number] then
    local record = storage.spawners[number]
    if record then spawners.sync(record) else state.bind_structure(entity, Squad.MODE.assemble) end
    return
  end
  local fd = state.force_data(entity.force)
  local field = SINGLE_FIELD[kind]
  if field then
    local existing = fd[field]
    -- a clone of the current one (moved by another mod) takes over; the source goes away
    if existing and existing.valid and existing.force ~= entity.force then
      state.bind_structure(existing, Squad.MODE.assemble)
      existing = fd[field]
    end
    if existing and existing.valid and existing ~= entity and not (event and event.source == existing) then
      if event then refuse(entity, event) end
      return
    end
    fd[field] = entity
    state.track_structure(entity, kind)
    return
  end
  fd[kind][entity.unit_number] = entity
  state.track_structure(entity, kind)
  if kind == "counters" then fd.counters_dirty = true end
end

local function on_built(event)
  local entity = event.entity or event.destination
  if not (entity and entity.valid) then return end
  local name = entity.name
  if is_droid[name] then
    if droids.allowed(entity) then
      spawners.adopt(entity, nil, event.name == defines.events.on_built_entity)
    end
    return
  end
  if name == POD then
    pods.on_built(event)
    return
  end
  local kind = BUILDING_KIND[name]
  if kind then
    register_building(entity, kind, event)
  end
end

local function forget_structure(unit_number)
  local record, spawner = state.untrack_structure(unit_number)
  if not record then return end
  spawners.removed(spawner, unit_number, record.force)
  local fd = storage.forces[record.force]
  if not fd then return end
  local kind = record.kind
  local field = SINGLE_FIELD[kind]
  if field then
    local current = fd[field]
    if current and not current.valid then
      fd[field] = nil
    end
    return
  end
  fd[kind][unit_number] = nil
  if kind == "assemblers" then
    fd.retreats[unit_number] = nil
    fd.threats[unit_number] = nil
  elseif kind == "stations" then
    state.release_garrison(fd, unit_number, Squad.MODE.assemble)
  end
end

local function forget_entity(unit_number)
  if not unit_number or unit_number == 0 then return end
  if storage.units[unit_number] then
    storage.units[unit_number] = nil
    storage.kills[unit_number] = nil
    storage.mines[unit_number] = nil
    storage.mine_tick[unit_number] = nil
    local id = storage.unit_squad[unit_number]
    if id then
      local squad = storage.squads[id]
      if squad then
        Squad.remove(squad, unit_number)
      else
        storage.unit_squad[unit_number] = nil
      end
    end
    return
  end
  if storage.pods[unit_number] then
    storage.pods[unit_number] = nil -- destroyed before it opened: the squad is lost
    return
  end
  forget_structure(unit_number)
end

local function on_object_destroyed(event)
  if event.type == defines.target_type.entity then forget_entity(event.useful_id) end
end

local function collect_before_removal(event)
  local entity = event.entity
  local record = entity.valid and storage.spawners[entity.unit_number]
  if record then spawners.collect_completed(record) end
end

local function crafted(event)
  local entity = event.entity
  if not (entity and entity.valid) then return end
  local kind = BUILDING_KIND[entity.name]
  if kind ~= "assemblers" and kind ~= "stations" then return end
  local number = entity.unit_number
  if not storage.spawners[number] then register_building(entity, kind) end
  local record = storage.spawners[number]
  if record then spawners.on_crafted(record, event) end
end

local function moved(event)
  local entity = event.entity
  if not (entity and entity.valid) then return end
  local record = storage.spawners[entity.unit_number]
  if record then spawners.sync(record) end
  if is_droid[entity.name] and droids.allowed(entity) then spawners.adopt(entity, nil, false) end
end

------------------------------------------------------------------------------------------
-- Ticks

local scratch = {} -- reused id list (never stored)

local function on_tick(event)
  if not compat.unit_control then
    local bucket = storage.buckets[event.tick % config.BUCKETS + 1]
    if next(bucket) ~= nil then
      -- copy first: updates may create and delete squads
      local n = 0
      for id in pairs(bucket) do
        n = n + 1
        scratch[n] = id
      end
      local squads = storage.squads
      for i = 1, n do
        local squad = squads[scratch[i]]
        scratch[i] = nil
        if squad then ai.update(squad) end
      end
    end
  end
  spawners.on_tick()
end

local function on_ai_command_completed(event)
  if compat.unit_control then return end
  local unit_number = event.unit_number
  local unit = storage.units[unit_number]
  if unit then
    if event.was_distracted and unit.valid then ai.retarget(unit) end
    return
  end
  -- a squad finished its order: look for the next one on its next update
  local id = storage.groups[unit_number]
  if id and event.result == defines.behavior_result.success then
    local squad = storage.squads[id]
    if squad and not squad.qrf then squad.order.dirty = true end
  end
end

------------------------------------------------------------------------------------------
-- Lifecycle

--- Finds the mod's buildings and droids on every surface (new game, mod added, or a
--- fresh storage schema).
local function rescan()
  local names = {}
  for name in pairs(BUILDING_KIND) do
    if prototypes.entity[name] then names[#names + 1] = name end
  end
  for _, surface in pairs(game.surfaces) do
    for _, entity in pairs(surface.find_entities_filtered({name = names})) do
      register_building(entity, BUILDING_KIND[entity.name], nil)
    end
    for _, droid in pairs(surface.find_entities_filtered({name = droids.names})) do
      if droids.allowed(droid) then
        spawners.adopt(droid, nil, false)
        ranks.mark(droid)
      end
    end
  end
end

--- Drops references to entities that disappeared without an event (removed prototypes).
local function cleanup()
  for unit_number, unit in pairs(storage.units) do
    if not unit.valid then forget_entity(unit_number) end
  end
  for unit_number, record in pairs(storage.structures) do
    local fd = storage.forces[record.force]
    local entity
    if fd then
      local field = SINGLE_FIELD[record.kind]
      if field then
        entity = fd[field]
      else
        entity = fd[record.kind][unit_number]
      end
    end
    if not (entity and entity.valid and entity.unit_number == unit_number) then
      forget_structure(unit_number)
    elseif storage.spawners[unit_number] then
      -- Reconsider parked optional kinds before the next deployment pass.
      queue.resume(storage.spawners[unit_number])
      -- Capture paid work left between polls in a save from before recipe events.
      spawners.collect_completed(storage.spawners[unit_number])
    else
      state.bind_structure(entity, Squad.MODE.assemble)
    end
  end
  for player_index in pairs(storage.selection) do
    if not game.get_player(player_index) then tools.deselect(player_index) end
  end
  for _, key in pairs({"kills", "mines", "mine_tick"}) do
    for unit_number in pairs(storage[key]) do
      if not storage.units[unit_number] then storage[key][unit_number] = nil end
    end
  end
  for unit_number, record in pairs(storage.pods) do
    if not record.entity.valid then
      storage.pods[unit_number] = nil
    elseif record.retries then
      record.open_tick, record.retries = game.tick, nil
    end
  end
end

local function on_init()
  cache.refresh()
  state.init()
  rescan()
end

local function on_configuration_changed()
  cache.refresh()
  if storage.schema ~= state.SCHEMA then
    -- no migrations: start over and pick up what is on the map
    state.init()
    rescan()
  else
    cleanup()
  end
end

local function on_forces_merging(event)
  territory.merge_forces(event.source, event.destination)
  local source = storage.forces[event.source.index]
  if not source then return end
  local destination = state.force_data(event.destination)
  local index = event.destination.index
  for id, squad in pairs(source.squads) do
    squad.force = event.destination
    squad.force_index = index
    squad.order.dirty = true
    destination.squads[id] = squad
  end
  for _, kind in pairs({"assemblers", "stations", "counters", "station_squad", "retreats", "threats"}) do
    for key, value in pairs(source[kind]) do
      destination[kind][key] = value
    end
  end
  for _, field in pairs(SINGLE_FIELD) do
    if not (destination[field] and destination[field].valid) then
      destination[field] = source[field]
    end
  end
  for _, record in pairs(storage.structures) do
    if record.force == event.source.index then record.force = index end
  end
  destination.counters_dirty = true
  storage.forces[event.source.index] = nil
end

local function on_gui_closed(event)
  gui.on_closed(event)
  local entity = event.entity
  if not (entity and entity.valid) or entity.name ~= B.counter then return end
  local fd = storage.forces[entity.force.index]
  if fd then fd.counters_dirty = true end -- a player may have edited the counter
end

local function on_settings_pasted(event)
  gui.on_settings_pasted(event)
  on_gui_closed({entity = event.destination, player_index = event.player_index})
end

--- Kill counter of the droids (script/ranks.lua) and the quick reaction force (script/qrf.lua).
local function on_entity_died(event)
  collect_before_removal(event)
  local cause = event.cause
  if cause and cause.valid and is_droid[cause.name] and cause.force.is_enemy(event.entity.force) then
    ranks.on_kill(cause)
  end
  qrf.on_entity_died(event)
end

local function on_player_left(event)
  tools.deselect(event.player_index)
  ranks.clear_hover(event.player_index)
  storage.rally_pick[event.player_index] = nil
  storage.pod_prebuild[event.player_index] = nil
  local player = game.get_player(event.player_index)
  if player then
    gui.close_window(player)
    gui.close_panel(player)
    gui.close_counter_panel(player)
  else
    storage.windows[event.player_index] = nil
  end
end

------------------------------------------------------------------------------------------
-- Inspection and commands for other mods and scenarios.

local MODE_NAME = {}
for name, value in pairs(Squad.MODE) do MODE_NAME[value] = name end

local function force_data_of(force)
  local f = game.forces[force]
  return f and storage.forces[f.index]
end

remote.add_interface("robotarmy-reforged", {
  --- Squads of a force: array of {id, size, mode, status, qrf, surface, position, station}.
  squads = function(force)
    local list = {}
    local fd = force_data_of(force)
    if not fd then return list end
    for id, squad in pairs(fd.squads) do
      list[#list + 1] = {
        id = id,
        size = squad.size,
        mode = MODE_NAME[squad.mode],
        status = Squad.status(squad),
        qrf = squad.qrf and (squad.qrf.returning and "returning" or "attacking") or nil,
        surface = squad.surface.valid and squad.surface.name or nil,
        position = {x = squad.pos.x, y = squad.pos.y},
        station = squad.station,
      }
    end
    return list
  end,
  --- Squad thresholds of a force.
  thresholds = function(force)
    local fd = force_data_of(force)
    local t = fd and fd.thresholds or {}
    local out = {}
    for key, spec in pairs(shared.thresholds) do out[key] = t[key] or spec.default end
    return out
  end,
  --- Sets a squad threshold of a force (same rules as the army window).
  set_threshold = function(force, key, value)
    local f = game.forces[force]
    if f then gui.set_threshold(state.force_data(f), key, value) end
  end,
  --- Droid assembler / guard station state: {pending, garrison, paused}.
  spawner = function(unit_number)
    local record = storage.spawners[unit_number]
    if not record then return nil end
    return {pending = queue.size(record), garrison = record.garrison, paused = record.entity.valid and record.entity.disabled_by_script}
  end,
  --- Sets the garrison size of a guard station.
  set_garrison = function(unit_number, value)
    local record = storage.spawners[unit_number]
    if record and record.station and record.entity.valid and type(value) == "number" and value == value then
      record.garrison = math.max(shared.garrison.min, math.min(shared.garrison.max, math.floor(value)))
    end
  end,
  --- Number of droids the mod tracks.
  tracked_units = function()
    return table_size(storage.units)
  end,
  --- Squad id of a droid, or nil.
  squad_of = function(unit_number)
    return storage.unit_squad[unit_number]
  end,
  --- Droid state: {kills, mines, rank, kind} or nil for an unknown droid.
  droid = function(unit_number)
    local entity = storage.units[unit_number]
    if not (entity and entity.valid) then return nil end
    return {kills = storage.kills[unit_number] or 0, mines = storage.mines[unit_number],
      rank = droids.rank[entity.name] or 0, kind = droids.kind[entity.name]}
  end,
  --- Starts (true) or ends (false) the base patrol of a squad.
  set_patrol = function(squad_id, on)
    local squad = storage.squads[squad_id]
    if squad then gui.set_patrol(squad, on) end
  end,
  --- Base chunks known for patrols of a force on a surface: {chunks = {{x, y}...}, seen, queued}.
  territory = function(force, surface_index)
    local f, surface = game.forces[force], game.get_surface(surface_index)
    return f and surface and territory.info(f, surface)
  end,
  --- Sets (x, y) or clears (no position) the rally point of a droid assembler; false if too far.
  set_rally = function(unit_number, x, y)
    local record = storage.spawners[unit_number]
    if not record then return false end
    if x == nil and y == nil then return spawners.set_rally(record, nil) end
    if type(x) ~= "number" or type(y) ~= "number" or x ~= x or y ~= y then return false end
    return spawners.set_rally(record, {x = x, y = y})
  end,
  --- Loads a squad into a drop pod item stack (LuaItemStack, empty pod); returns the count.
  pod_load = function(squad_id, stack)
    local squad = storage.squads[squad_id]
    return squad and pods.load(squad, stack) or 0
  end,
  --- Places a drop pod from an item stack (the stack is emptied); returns the pod entity.
  pod_place = function(stack, surface_index, position, force)
    local surface = game.get_surface(surface_index)
    return surface and pods.place_from_stack(stack, surface, position, force)
  end,
  --- A droid killed an enemy that the death filter of this mod does not see (the units of other
  --- hostile forces, e.g. the replicator droids of Robot Army: Replicator Citadel): counts the kill.
  credit_kill = function(droid)
    if droid and droid.valid and is_droid[droid.name] then ranks.on_kill(droid) end
  end,
})

------------------------------------------------------------------------------------------
-- Registration

local built_filter = {{filter = "name", name = POD}}
for name in pairs(BUILDING_KIND) do
  -- the loot chest prototype only exists with its startup setting on
  if name ~= B.loot or settings.startup[shared.setting.loot_chest].value then
    built_filter[#built_filter + 1] = {filter = "name", name = name}
  end
end
for _, name in pairs(droids.names) do
  built_filter[#built_filter + 1] = {filter = "name", name = name}
end

script.on_init(on_init)
script.on_load(cache.refresh)
script.on_configuration_changed(on_configuration_changed)

script.on_event(defines.events.on_built_entity, on_built, built_filter)
script.on_event(defines.events.on_robot_built_entity, on_built, built_filter)
script.on_event(defines.events.on_space_platform_built_entity, on_built, built_filter)
script.on_event(defines.events.script_raised_built, on_built, built_filter)
script.on_event(defines.events.script_raised_revive, on_built, built_filter)
script.on_event(defines.events.on_entity_cloned, on_built, built_filter)
script.on_event(defines.events.script_raised_teleported, moved, built_filter)
script.on_event(defines.events.on_object_destroyed, on_object_destroyed)
state.deployment_events = true
for recipe_name in pairs(shared.deploy_to_unit) do
  local recipe = prototypes.recipe[recipe_name]
  if recipe and recipe.on_crafted_event then
    script.on_event(recipe.on_crafted_event, crafted)
  elseif recipe then
    state.deployment_events = false -- a modified recipe still needs the old counter fallback
  end
end
local deployer_filter = {{filter = "name", name = B.assembler}, {filter = "name", name = B.station}}
for _, event in ipairs({defines.events.on_pre_player_mined_item, defines.events.on_robot_pre_mined,
    defines.events.on_space_platform_pre_mined, defines.events.script_raised_destroy}) do
  script.on_event(event, collect_before_removal, deployer_filter)
end

script.on_event(defines.events.on_tick, on_tick)
script.on_nth_tick(config.CIRCUIT_PERIOD, circuit.on_nth_tick)
script.on_nth_tick(config.GUI_PERIOD, function(event)
  if next(storage.selection) then tools.refresh() end
  gui.refresh()
  if next(storage.hover) then ranks.refresh_hover() end
  if next(storage.pods) then pods.on_nth_tick(event.tick) end
end)
script.on_nth_tick(config.TERRITORY_PERIOD, territory.on_nth_tick)
script.on_event(defines.events.on_ai_command_completed, on_ai_command_completed)
script.on_event(defines.events.on_entity_died, on_entity_died, qrf.event_filter)
script.on_event(defines.events.on_selected_entity_changed, ranks.on_selected_entity_changed)
script.on_event(defines.events.on_player_cursor_stack_changed, tools.on_cursor_changed)
script.on_event(defines.events.on_pre_build, pods.on_pre_build)

script.on_event(defines.events.on_player_selected_area, tools.on_selected_area)
script.on_event(defines.events.on_player_alt_selected_area, tools.on_alt_selected_area)
script.on_event(defines.events.on_player_reverse_selected_area, tools.on_reverse_selected_area)
script.on_event(defines.events.on_player_alt_reverse_selected_area, tools.on_alt_reverse_selected_area)

script.on_event(defines.events.on_gui_opened, gui.on_opened)
script.on_event(defines.events.on_gui_closed, on_gui_closed)
script.on_event(defines.events.on_gui_click, gui.on_click)
script.on_event(defines.events.on_gui_value_changed, gui.on_value_changed)
script.on_event(defines.events.on_gui_confirmed, gui.on_confirmed)
script.on_event(defines.events.on_entity_settings_pasted, on_settings_pasted)
script.on_event(defines.events.on_lua_shortcut, function(event)
  if event.prototype_name ~= shared.army_shortcut then return end
  local player = game.get_player(event.player_index)
  if player then gui.toggle_window(player) end
end)
script.on_event(shared.army_shortcut, function(event)
  local player = game.get_player(event.player_index)
  if player then gui.toggle_window(player) end
end)

script.on_event(defines.events.on_forces_merging, on_forces_merging)
script.on_event(defines.events.on_player_left_game, on_player_left)
script.on_event(defines.events.on_player_removed, on_player_left)
script.on_event(defines.events.on_player_changed_force, on_player_left)
script.on_event(defines.events.on_runtime_mod_setting_changed, cache.refresh)
