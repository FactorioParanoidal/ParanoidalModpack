local zone=require('__Paranoidal-Nuclear__.controls.zone')
local bridge=require('controls.bridge')
local panel=require('controls.zone-ui')
local events=defines.events
local filters={}
for _,name in ipairs(bridge.shells) do
  if prototypes.entity[name] then filters[#filters+1]={filter='name',name=name} end
end
local function bootstrap()
  bridge.bootstrap()
  -- Unlock only on introduction, not on every unrelated configuration change.
  if prototypes.entity[zone.helion] and not storage.pnuc_helion_known then
    for _,f in pairs(game.forces) do
      local tech=f.technologies['angels-fusion-power-1'];local recipe=f.recipes[zone.helion]
      if tech and tech.researched and recipe and not recipe.enabled then recipe.enabled=true end
    end
  end
  storage.pnuc_helion_known=prototypes.entity[zone.helion]~=nil
  storage.pnuc_instruments=3
  for _,cfg in pairs(storage.pnuc_helion_prefs or {}) do cfg.muted=nil;cfg.page=nil end
end
script.on_init(bootstrap)
script.on_configuration_changed(bootstrap)
local function register(e)
  local entity=e.destination or e.entity
  if not (entity and entity.valid) then return end
  zone.add(entity,e.tags,e.source and e.source.valid and zone.get(e.source.unit_number))
  bridge.bind(entity)
end
for _,event in ipairs({events.on_built_entity,events.on_robot_built_entity,events.script_raised_built,
    events.script_raised_revive,events.on_entity_cloned}) do script.on_event(event,register,filters) end
script.on_event(events.script_raised_teleported,function(e) bridge.bind(e.entity) end,filters)
script.on_event(events.on_player_setup_blueprint,zone.blueprint)
script.on_event(events.on_entity_settings_pasted,zone.copy)
script.on_event(events.on_object_destroyed,function(e)
  local id=zone.destroyed(e);if id then bridge.retire(id) end
end)
script.on_event({events.on_player_joined_game,events.on_player_changed_surface,events.on_player_changed_force,
    events.on_player_controller_changed,events.on_player_respawned},bridge.changed)
script.on_event(events.on_pre_player_removed,bridge.abandon)
script.on_event(events.on_player_repaired_entity,bridge.repair)
script.on_event(events.on_marked_for_deconstruction,function(e)
  local entity=e.entity
  local b=entity.valid and zone.get(entity.unit_number)
  if b and (b.fusion or bridge.occupied(entity.unit_number)) then entity.cancel_deconstruction(entity.force) end
end,filters)
script.on_nth_tick(zone.period,function(e) zone.tick(e.tick);panel.tick() end)
script.on_nth_tick(30,function()
  bridge.tick()
end)
script.on_event(events.on_tick,function(e)
  -- Local working copies may change without a version bump. Rebind old plots
  -- before running their first frame, even when configuration_changed is absent.
  if storage.pnuc_instruments~=3 then bootstrap() end
  bridge.fast(e.tick)
end)
local function open(event)
  local p=game.get_player(event.player_index)
  local b=bridge.instrument(p,nil,true)
  if b then panel.open(p,b);return end
  local entity=p.selected
  if entity and entity.valid and zone.tiers[entity.name] then
    panel.open(p,zone.get(entity.unit_number) or bridge.bind(entity))
  else
    local sites=remote.interfaces.RocketSiloCon
    if sites and sites.open_helion_site and remote.call('RocketSiloCon','open_helion_site',p.index) then return end
    p.print({'pnuc-zone.point'})
  end
end
script.on_event('pnuc-gallery-interact',panel.click)
script.on_event('pnuc-pool-remove',panel.click)
script.on_event(events.on_selected_entity_changed,panel.hover)
script.on_event('pnuc-open',open)
script.on_event(events.on_lua_shortcut,function(e) if e.prototype_name=='pnuc-open' then open(e) end end)
script.on_event(events.on_gui_opened,function(e)
  if e.entity and e.entity.valid and zone.tiers[e.entity.name] then panel.panel_open(game.get_player(e.player_index),e.entity) end
end)
script.on_event(events.on_gui_closed,function(e)
  local v=zone.players()[e.player_index]
  if v and not v.pool and (e.element and e.element.valid and e.element.name==panel.editor
    or not v.draft and e.entity and e.entity.valid and zone.tiers[e.entity.name]) then panel.close(game.get_player(e.player_index)) end
end)
local changed={mode=events.on_gui_selection_state_changed,depth=events.on_gui_value_changed,
  tune=events.on_gui_value_changed}
script.on_event({events.on_gui_click,events.on_gui_value_changed,events.on_gui_selection_state_changed},function(e)
  local o=e.element
  if not (o and o.valid and o.get_mod()==script.mod_name) then return end
  if o.name==bridge.use then open(e);return end
  local action=o.tags.pnuc_zone
  if action and e.name==(changed[action] or events.on_gui_click) then panel.action(e) end
end)
script.on_event(events.on_player_left_game,function(e) panel.close(game.get_player(e.player_index)) end)
script.on_event(events.on_player_removed,function(e) panel.remove(e.player_index) end)
