-- Single event owner. Every built-in event has one subscription in this mod; dispatch below is disjoint by prototype.
local Mo = require("mo.shared")
local Droid = require("mo.script.droid")
local MoState = require("mo.script.state")
local Tracks = require("mo.script.tracks")
local Paving = require("mo.script.paving")
local Reactions = require("mo.script.reactions")
local Nan = require("nane.shared")
local NanState = require("nane.script.state")
local Nanny = require("nane.script.nanny")
local Memory = require("nane.script.memory")
local Abilities = require("nane.script.abilities")
local NanHooks = require("nane.script.hooks")
local C = require("field.shared")
local R = require("field.runtime.registry")
local Jobs = require("field.runtime.jobs")
local Field = require("field.runtime.ui")
local Menu = require("menu")
local Names = require("menu-names")
local e = defines.events
local on = script.on_event
local nth = script.on_nth_tick

local function service_tick(event)
  Droid.on_tick(event)
  Jobs.tick(event.tick)
end

-- Only physical stations need the per-tick dispatch. Retained cargo and NAN-E's
-- separate half-second service do not. This must also be derivable read-only on load.
local ticking, floor_events = false, false
local function sync_service()
  local mo = MoState.s
  local cleaners = not not (mo and mo.docks and next(mo.docks) ~= nil)
  if floor_events ~= cleaners then
    floor_events = cleaners
    on({e.on_player_built_tile, e.on_robot_built_tile}, cleaners and Paving.built or nil)
  end
  local want = cleaners or R.has_service()
  if ticking ~= want then
    ticking = want
    on(e.on_tick, want and service_tick or nil)
  end
end
Droid.activity_changed = sync_service
R.activity_changed = sync_service

local function setup()
  storage.droid = storage.droid or Droid.new_storage()
  MoState.s = storage.droid
  storage.nan_e = storage.nan_e or NanState.new_storage()
  NanState.s = storage.nan_e
  if not R.state() then R.init() end
  sync_service()
  NanHooks.register_foreign_events()
end

script.on_init(function()
  setup()
  Menu.reset()
end)
script.on_load(function()
  MoState.s = storage.droid
  NanState.s = storage.nan_e
  sync_service()
  NanHooks.register_foreign_events()
end)
script.on_configuration_changed(function()
  setup()
  for key, value in pairs(Droid.new_storage()) do
    if MoState.s[key] == nil then MoState.s[key] = value end
  end
  MoState.s.forces = {}
  Droid.rebuild_indexes()
  NanState.fill(NanState.s)
  NanState.s.camp_index = nil
  if not prototypes.entity["bnl-old-expedition"] and NanState.s.axiom6.state == "searching" then
    NanState.s.axiom6.state = "none"
  end
  Jobs.audit(game.tick)
  Menu.reset()
end)

local function filters(list)
  local out = {}
  for i, name in ipairs(list) do out[i] = {filter = "name", name = name, mode = "or"} end
  return out
end

local beacon = "bnl-distress-beacon"
local function built(event)
  local entity = event.entity
  if not (entity and entity.valid) then return end
  local name = entity.name
  if name == Mo.dock then Droid.on_built(event)
  elseif name == Nan.husk then Nanny.on_built(event)
  elseif name == C.terminal then R.built(entity)
  elseif name == beacon then Memory.on_beacon_built(event) end
end

local player_names = {Mo.dock, Nan.husk, C.terminal}
if prototypes.entity[beacon] then player_names[#player_names + 1] = beacon end
on(e.on_built_entity, built, filters(player_names))
for _, id in ipairs{e.on_robot_built_entity, e.script_raised_built, e.script_raised_revive} do
  on(id, built, filters{Mo.dock, Nan.husk, C.terminal})
end
on(e.on_space_platform_built_entity, built, filters{Mo.dock, Nan.husk, C.terminal})

local clone_names = {Mo.dock, Mo.bot, Mo.proxy, C.charge, C.charge_power}
for _, role in ipairs(C.roles) do
  local d = C.role[role]
  clone_names[#clone_names + 1] = d.dock
  clone_names[#clone_names + 1] = d.body
  if d.port then clone_names[#clone_names + 1] = d.port end
end
on(e.on_entity_cloned, function(event)
  local entity = event.destination
  if not (entity and entity.valid) then return end
  if entity.name == Mo.dock or entity.name == Mo.bot or entity.name == Mo.proxy then Droid.on_entity_cloned(event)
  else R.cloned(entity) end
end, filters(clone_names))

on(e.on_player_mined_entity, function(event)
  local entity = event.entity
  if not (entity and entity.valid) then return end
  if entity.name == Mo.dock then Droid.on_dock_mined(event)
  else Memory.on_player_mined(event) end
end, {{filter = "name", name = Mo.dock}, {filter = "type", type = "simple-entity", mode = "or"},
  {filter = "type", type = "simple-entity-with-owner", mode = "or"}, {filter = "type", type = "container", mode = "or"}})
on(e.on_robot_mined_entity, Droid.on_dock_mined, filters{Mo.dock})
on(e.on_space_platform_mined_entity, Droid.on_dock_mined, filters{Mo.dock})

local death_names = {Mo.bot, Nan.unit}
for _, role in ipairs(C.roles) do
  local d = C.role[role]
  death_names[#death_names + 1] = d.dock
  death_names[#death_names + 1] = d.body
end
on(e.on_entity_died, function(event)
  local entity = event.entity
  if not (entity and entity.valid) then return end
  if entity.name == Mo.bot then Droid.on_bot_died(event)
  elseif entity.name == Nan.unit then Nanny.on_unit_died(event)
  else R.died(entity) end
end, filters(death_names))
on(e.on_entity_damaged, function(event)
  local entity = event.entity
  if not (entity and entity.valid) then return end
  if entity.name == Mo.bot then Droid.on_bot_damaged(event) else Abilities.on_damaged(event) end
end, {{filter = "type", type = "character"}, {filter = "name", name = Nan.unit, mode = "or"},
  {filter = "name", name = Mo.bot, mode = "or"}})
on(e.on_object_destroyed, function(event)
  Droid.on_object_destroyed(event)
  R.destroyed(event.registration_number)
end)

on({e.on_player_rotated_entity, e.on_player_flipped_entity}, Droid.on_dock_turned)
local movable_docks = {Mo.dock}
for _, name in ipairs(C.docks) do movable_docks[#movable_docks + 1] = name end
on(e.script_raised_teleported, function(event)
  local dock = event.entity
  if not (dock and dock.valid) then return end
  if dock.name == Mo.dock then Droid.on_dock_moved(dock)
  elseif C.station[dock.name] then Jobs.on_dock_moved(dock, event.tick) end
end, filters(movable_docks))
on({e.on_surface_deleted, e.on_surface_cleared}, Droid.on_surface_gone)
on(e.on_pre_surface_deleted, function(event)
  R.surface(event.surface_index, true)
  Nanny.on_surface_retiring(game.get_surface(event.surface_index))
  Memory.on_surface_retiring(event.surface_index)
end)
on(e.on_pre_surface_cleared, function(event)
  R.surface(event.surface_index, false)
  Nanny.on_surface_retiring(game.get_surface(event.surface_index))
  Memory.on_surface_retiring(event.surface_index)
end)
on(e.on_ai_command_completed, Droid.on_ai_command_completed)
on(e.on_script_trigger_effect, Droid.on_script_trigger_effect)
on(e.on_research_finished, function(event)
  Droid.on_research_changed(event)
  NanHooks.research_finished(event)
  Menu.refresh_buttons(event.research.force.connected_players)
end)
on(e.on_research_reversed, function(event)
  Droid.on_research_changed(event)
  Jobs.force_reset(event.research.force, event.tick)
  if event.research.name == Nan.tech.lamp or event.research.name == Nan.tech.umbrella then
    Abilities.reconcile_force(event.research.force)
  end
  Menu.refresh_buttons(event.research.force.connected_players)
end)
on(e.on_force_created, Droid.on_force_changed)
on(e.on_technology_effects_reset, function(event)
  Droid.on_force_changed(event)
  Jobs.force_reset(event.force, event.tick)
  Abilities.reconcile_force(event.force)
end)
on(e.on_forces_merged, function(event)
  Droid.on_forces_merged(event)
  Jobs.merge(event.source_index, event.destination, event.tick)
  Memory.merge(event.source_index, event.destination, event.source_name)
  Abilities.reconcile_force(event.destination)
end)
on(e.on_force_reset, function(event)
  Droid.on_force_changed(event)
  Jobs.force_reset(event.force, event.tick)
  Abilities.reconcile_force(event.force)
end)

on(e.on_player_changed_position, Tracks.on_player_changed_position)
on(e.on_selected_entity_changed, Nanny.on_selected_entity_changed)
on(e.on_player_repaired_entity, Nanny.on_player_repaired, filters{Nan.husk})
on(e.on_gui_opened, Memory.on_gui_opened)
on(e.on_chunk_generated, Memory.on_chunk_generated)
on(e.on_player_died, function(event)
  NanHooks.player_died(event)
  Menu.dismiss(event)
end)
on(e.on_player_respawned, NanHooks.player_respawned)
on(e.on_player_removed, function(event)
  local index = event.player_index
  Tracks.on_player_removed(event)
  Droid.on_player_removed(index)
  Reactions.forget_player(index)
  Nanny.remove(index)
  NanState.s.gui[index] = nil
  Menu.remove(index)
end)

local function button(event)
  local player = game.get_player(event.player_index)
  if player then Menu.button(player) end
end
on({e.on_player_created, e.on_player_joined_game}, button)
on(e.on_runtime_mod_setting_changed, function(event)
  Tracks.on_setting_changed(event)
  Reactions.on_setting_changed(event)
  if event.setting == Names.button_setting and event.player_index then button(event) end
end)
on(Names.input, function(event)
  local player = game.get_player(event.player_index)
  if player then Menu.toggle(player) end
end)
on(e.on_gui_click, Menu.click)
on(e.on_gui_selection_state_changed, Menu.selection)
on(e.on_gui_confirmed, Field.confirm)
on(e.on_gui_checked_state_changed, Field.checked)
on(e.on_gui_closed, Menu.closed)
on({e.on_player_display_scale_changed, e.on_player_display_resolution_changed}, Menu.resize)
on(e.on_player_changed_force, function(event)
  Menu.dismiss(event)
  Nanny.on_player_changed_force(event)
  button(event)
end)
on({e.on_player_changed_surface, e.on_player_left_game}, function(event)
  NanHooks.cancel_round(event)
  Menu.dismiss(event)
end)

nth(30, function(event)
  Nanny.update(event)
  Menu.tick()
end)
nth(60, function(event)
  NanHooks.second(event)
  -- Covers body spawn/loss (including the owners' scripted changes without a build event).
  Menu.refresh_buttons(game.connected_players)
end)
nth(300, Memory.poll_axiom6)
nth(Droid.forget_interval, Droid.forget)

remote.add_interface("droid-m-o", Droid.remote)
