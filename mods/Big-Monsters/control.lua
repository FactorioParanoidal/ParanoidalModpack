require('util')
mf_mod_name = 'Big-Monsters'
mf_camera_chart = true
mf_Camera_Default_Icon = '[img=utility/gps_map_icon]'
require('__mferrari_lib__/cameras')
require('__mferrari_lib__/mf_lib')
require('__mferrari_lib__/particles')

local policy = require('scripts.policy')
local terrain = require('scripts.terrain')
local bosses = require('scripts.bosses')
local events = require('scripts.events')
local soldiers = require('scripts.soldiers.director')
local e = defines.events

local silo_names = {'rsc-silo-stage1', 'rsc-silo-stage1-serlp', 'rocket-silo'}
local silo_filters = {}
for i, name in ipairs(silo_names) do silo_filters[i] = {filter='name', name=name} end

local function integrations()
  local interfaces = remote.interfaces
  if interfaces.warptorio2 and interfaces.warptorio2.get_event then
    local id = remote.call('warptorio2', 'get_event', 'on_post_warp')
    if id then script.on_event(id, policy.warp) end
  end
  if interfaces.PlayerBodyAbduction and interfaces.PlayerBodyAbduction.get_on_corpse_feasted then
    local id = remote.call('PlayerBodyAbduction', 'get_on_corpse_feasted')
    if id then script.on_event(id, bosses.feasted) end
  end
end

local function setup()
  cam_on_init()
  policy.setup()
  storage.bm_volcano = storage.bm_volcano or {}
  storage.biterzillas = storage.biterzillas or {}
  storage.invasions = storage.invasions or {}
  storage.gleba_invasions = {} -- legacy pod tracking is no longer active
  storage.rocket_silos = storage.rocket_silos or {}
  storage.other_enemies = storage.other_enemies or {}
  storage.next_wave = storage.next_wave or {}
  storage.bm_wave_due = nil
  storage.vanilla_biter_spawners = {'biter-spawner', 'spitter-spawner'}
end

-- Recover silent construction and prototype migrations without firing a build
-- attack or reordering surviving sites (the order determines random draws).
local function reconcile_silos()
  local names, seen, sites = {}, {}, {}
  for _, name in ipairs(silo_names) do if prototypes.entity[name] then names[#names+1] = name end end
  local function include(entity)
    if entity.valid and not seen[entity.unit_number] then
      seen[entity.unit_number] = true
      sites[#sites+1] = entity
    end
  end
  for _, silo in ipairs(storage.rocket_silos) do include(silo) end
  if #names > 0 then
    for _, surface in pairs(game.surfaces) do
      for _, silo in pairs(surface.find_entities_filtered{name=names}) do include(silo) end
    end
  end
  storage.rocket_silos = sites
end

script.on_init(function()
  setup()
  storage.autoplaced_worms_removed = true
  integrations()
  reconcile_silos()
end)

script.on_load(integrations)
script.on_configuration_changed(function()
  setup()
  reconcile_silos()
  for _, state in pairs(storage.biterzillas) do
    state.target, state.stuck, state.last_hp, state.last_dist = nil, nil, nil, nil
    state.kind, state.ammo_prev = nil, nil
  end
  if not storage.autoplaced_worms_removed then
    terrain.remove_autoplaced()
    storage.autoplaced_worms_removed = true
  end
end)

script.on_event(e.on_gui_click, cam_on_gui_click)
script.on_event(e.on_runtime_mod_setting_changed, policy.settings_changed)
script.on_event(e.on_player_joined_game, policy.join)
-- A camera charts the area for the viewer's force. Never carry the previous
-- team's raid coordinates into another force, even for one camera update.
script.on_event({e.on_player_changed_force, e.on_pre_player_removed}, function(event)
  local player = game.get_player(event.player_index)
  if player then CloseAllCamerasForPlayer(player) end
  if event.name == e.on_pre_player_removed then policy.remove_player(event) end
end)
script.on_event(e.on_entity_died, terrain.died, {{filter='name', name='bm-volcano'}})
script.on_event(e.on_player_mined_entity, events.mined, {{filter='type', type='tree'}})
script.on_event(e.on_surface_created, policy.created)
script.on_event(e.on_surface_renamed, policy.renamed)

local function remove_surface_events(event)
  local surface = game.get_surface(event.surface_index)
  if not surface then return end
  events.clear_surface(surface)
  close_all_cameras_from_surface(surface)
  if event.name == e.on_pre_surface_deleted then policy.deleted(surface.name) end
end
script.on_event({e.on_pre_surface_deleted, e.on_pre_surface_cleared}, remove_surface_events)
script.on_event(e.on_forces_merged, function(event)
  del_list(storage.player_forces, event.source_name)
end)

local function built(event) events.track_silo(event.entity, true) end
for _, id in ipairs({e.on_built_entity, e.on_robot_built_entity, e.on_space_platform_built_entity, e.script_raised_built, e.script_raised_revive}) do
  script.on_event(id, built, silo_filters)
end
script.on_event(e.on_entity_cloned, function(event) events.track_silo(event.destination, false) end, silo_filters)

script.on_nth_tick(3600, events.minute)
script.on_nth_tick(30, soldiers.tick)
script.on_nth_tick(60, function(event)
  cam_on_tick(event)
  terrain.invasions()
  bosses.tick(event.tick)
end)
script.on_nth_tick(180, function(event)
  events.wave(event.tick)
  terrain.erupt(event.tick)
end)

local function destroy_all()
  soldiers.cancel()
  storage.invasions, storage.gleba_invasions, storage.next_wave, storage.bm_wave_due = {}, {}, {}, nil
  local tracked, volcanoes, others = storage.biterzillas, storage.bm_volcano, storage.other_enemies
  storage.biterzillas, storage.bm_volcano, storage.other_enemies = {}, {}, {}
  for _, state in pairs(tracked) do
    if state.entity and state.entity.valid then state.entity.destroy() end
  end
  for i = #volcanoes, 1, -1 do
    local volcano = volcanoes[i].volcano
    if volcano and volcano.valid then volcano.destroy() end
  end
  for _, entity in pairs(others) do if entity.valid then entity.destroy() end end
end

-- create_event(event_name?, surface_name?, force_name?) selects a random
-- event when the name is omitted. create_silo_event(event_name?) applies
-- one selection to the eligible silos of each surface.
remote.add_interface('bigmonster', {
  create_event=events.create, create_silo_event=events.silos, destroy_all=destroy_all,
  exclude_surface=policy.exclude_surface, add_surface=policy.add_surface,
  add_planet=policy.add_planet, remove_planet=policy.remove_planet,
  exclude_player_force=function(name) if name then del_list(storage.player_forces, name) end end,
  add_player_force=function(name) if name then add_list(storage.player_forces, name) end end
})
