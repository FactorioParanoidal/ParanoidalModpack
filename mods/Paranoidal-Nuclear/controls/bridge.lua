-- Nuclear owns reactor state and room contents. Factorissimo owns plots, travel, permissions and evacuation.
local G=require('__Paranoidal-Nuclear__.controls.gallery')
local Z=require('__Paranoidal-Nuclear__.controls.zone')
local E=require('__Paranoidal-Nuclear__.controls.helion-emergency')
local Audio=require('__Paranoidal-Nuclear__.controls.helion-audio')
local Magnets=require('__Paranoidal-Nuclear__.controls.helion-magnets')
local H={use='pnuc_gallery_use'}
local API='factorissimo-external-rooms'
local CALLBACKS='pnuc-external-rooms'
local shells={Z.helion}
for _,name in ipairs(Z.names) do shells[#shells+1]=name end
H.shells=shells
local function st()
  local a=storage.pnuc_external_bridge
  if not a then
    a={rooms={},visits={},bindings={},by_binding={},reservations={},host_states={},last_notice={}}
    storage.pnuc_external_bridge=a
  end
  return a
end
local function valid(o) return o and o.valid end
local function api()
  local r=remote.interfaces[API]
  if not r then return end
  for _,k in ipairs({'get_api_info','register_kind','bind_host','enter','leave','get_visit','get_host_state','retire'}) do if not r[k] then return end end
  local ok,info=pcall(remote.call,API,'get_api_info')
  if ok and info and info.major==1 and info.capabilities and info.capabilities.fixed_host and info.capabilities.named_doors and info.capabilities.observer_visit and info.capabilities.approved_cleanup_entities then return r end
end
local get=Z.get
local function reservations(id)
  for _,ticket in pairs(st().reservations) do if ticket.unit==id then return true end end
  return false
end
local function occupied(id)
  local a=st();local snapshot=a.host_states[a.bindings[id]]
  return reservations(id) or snapshot and snapshot.occupants+snapshot.reservations>0 or false
end
local function mineable(b)
  b.hall_occupied=occupied(b.entity.unit_number)
  Z.mineable(b)
end
local allowed={'start_walking','gui_click','open_character_gui','clear_cursor','open_gui','custom_input',
  'gui_value_changed','gui_selection_state_changed','gui_checked_state_changed'}
local function door(t,side)
  local outside=t==4 and 5 or t+1.5;local inside=G.half(t);local north=side<0
  local outward=north and {defines.direction.north,defines.direction.northeast,defines.direction.northwest}
    or {defines.direction.south,defines.direction.southeast,defines.direction.southwest}
  local inward=north and {defines.direction.south,defines.direction.southeast,defines.direction.southwest}
    or {defines.direction.north,defines.direction.northeast,defines.direction.northwest}
  local outside_trigger={{-1.32,north and -outside-1.85 or outside-.32},{1.32,north and -outside+.32 or outside+1.85}}
  local axis=t==4 and G.helion_axis or 0
  local inside_trigger={{axis-1.65,north and -inside-1.93 or inside+.45},{axis+1.65,north and -inside-.45 or inside+1.93}}
  local exterior={};for _,d in ipairs({1.15,2.15,3.15}) do for _,dx in ipairs({0,-1,1}) do exterior[#exterior+1]={dx,(north and -1 or 1)*(outside+d)} end end
  -- Land on the outer walk, behind the exit trigger of the selected door.
  local landing=t==4 and 10.5 or inside-.95
  local interior={};for _,dx in ipairs({0,-.75,.75}) do interior[#interior+1]={axis+dx,side*landing} end
  return {outside={trigger=outside_trigger,directions=inward,landings=exterior},inside={trigger=inside_trigger,directions=outward,landings=interior}}
end
local function kind(name)
  local t=Z.tiers[name]
  return {provider='Paranoidal-Nuclear',kind='active-'..t,geometry_rev=1,host_names={name},panel_entry=true,
    host_directions={defines.direction.north},environment='observer-v1',visit_region={{-32,-32},{32,32}},write_bounds={{-32,-32},{32,32}},
    doors={north=door(t,-1),south=door(t,1)},policy={allowed_actions=allowed,repair_walkway=t==4},callbacks={interface=CALLBACKS,
      prepare_entry='prepare_entry',build_room='build_room',visit_changed='visit_changed',inspect_cleanup='inspect_cleanup',clear_room='clear_room'}}
end
local function register_kinds()
  local a=st();a.rejected_kinds={}
  for _,name in ipairs(shells) do
    if prototypes.entity[name] then
      local ok,result=pcall(remote.call,API,'register_kind',kind(name))
      if not(ok and result and result.ok) then
        a.rejected_kinds[name]=ok and result and (result.detail or result.code) or tostring(result)
        log('Nuclear room registration failed for '..name..': '..a.rejected_kinds[name])
      end
    end
  end
end
function H.bind(e,available)
  if not(valid(e) and e.unit_number and Z.tiers[e.name]) then return end
  local b=get(e.unit_number) or Z.add(e);if available==nil then available=api() end
  local rejected=st().rejected_kinds
  if not available or not rejected or rejected[e.name] then return b end
  local ok,result=pcall(remote.call,API,'bind_host',{provider='Paranoidal-Nuclear',kind='active-'..b.tier,geometry_rev=1,host=e})
  if ok and result and result.ok then
    local a=st();a.bindings[e.unit_number]=result.binding_id;a.by_binding[result.binding_id]=e.unit_number;a.api_error=nil
  elseif not ok or result then st().api_error=ok and result and result.code or tostring(result) end
  return b,ok and result or nil
end
local function active(p,id)
  local v=st().visits[p.index];local r=v and st().rooms[v.id]
  return v and v.id==id and v.state=='inside' and r and r.room_id==v.room_id and r.binding_id==v.binding_id
    and not r.retired and not r.building and not r.failed and valid(v.body) and p.character==v.body
    and p.connected and p.controller_type==defines.controllers.character and not p.driving and p.physical_surface==r.surface
    and p.force.index==v.force and r.surface.valid and valid(v.restricted) and p.permission_group==v.restricted
    and math.abs(p.physical_position.x-r.x)<32 and math.abs(p.physical_position.y-r.y)<32
end
function H.room(id) return st().rooms[id] end
function H.visit(index) return st().visits[index] end
local function confirmed(p,v)
  local interface=remote.interfaces[API];if not (interface and interface.get_visit) then return false end
  local ok,result=pcall(remote.call,API,'get_visit',{player_index=p.index})
  return ok and result and result.active and result.visit_id==v.visit_id and result.binding_id==v.binding_id
end
function H.access(p,b,check_service)
  if not (p and p.valid and b and valid(b.entity) and p.force==b.entity.force and active(p,b.entity.unit_number)) then return false end
  return not check_service or confirmed(p,st().visits[p.index])
end
function H.instrument(p,device,check_service)
  local v=st().visits[p.index];local r=v and st().rooms[v.id];local b=v and get(v.id)
  if not(r and b and H.access(p,b,check_service)) then return end
  if device and not G.target(r,device) then return end
  return b,'console',r
end
local function tools(p,r)
  local top=p.gui.top
  if r and r.gallery==2 then
    local e=top[H.use] or top.add{type='button',name=H.use,style='green_button'}
    e.caption={r.tier==4 and 'pnuc-helion.title' or 'pnuc-zone.title'}
    e.visible=active(p,r.id) and true or false
  end
end
local function close_tools(p)
  if not valid(p) then return end
  local e=p.gui.top[H.use];if e then e.destroy() end
  G.clear_selection(p.index);E.clear(p)
end
local function detach_local(index)
  local a=st();local v=a.visits[index]
  a.visits[index]=nil;local p=game.get_player(index)
  if valid(p) then
    if v and v.prior_zoom and p.controller_type==defines.controllers.character then p.zoom=v.prior_zoom end
    close_tools(p)
  end
  local b=v and get(v.id);if b and valid(b.entity) then mineable(b) end
end
local function hall_code(code)
  return ({['invalid-player']='hall-body',['cursor-busy']='hall-cursor',['marked-for-deconstruction']='hall-deconstruction',
    ['already-visiting']='hall-occupied',['permission-failed']='hall-permissions',['out-of-reach']='hall-door',['ambiguous-door']='hall-door'})[code] or 'hall-unavailable'
end
function H.enter(p,b,from)
  local bound,result=H.bind(b.entity);if not bound or not(result and result.ok) then return 'hall-unavailable' end
  local request={player_index=p.index,binding_id=result.binding_id,panel_entry=true}
  if from then
    if not H.access(p,from,true) then return 'hall-unavailable' end
    request.from_visit=H.visit(p.index).visit_id
  end
  local origin=from and from.entity.position or p.physical_position
  request.door_id=origin.y<b.entity.position.y and 'north' or 'south'
  local ok,answer=pcall(remote.call,API,'enter',request)
  if not ok then return 'hall-unavailable' end
  if not (answer and answer.ok) then return hall_code(answer and answer.code) end
  return 'hall-requested'
end
function H.retire(id)
  local a=st();local binding=a.bindings[id]
  if binding and api() then pcall(remote.call,API,'retire',{provider='Paranoidal-Nuclear',binding_id=binding}) end
  local r=a.rooms[id];if r then r.retired=true;G.sleep(r)
  elseif binding then -- A never-visited host has no clear_room callback.
    a.bindings[id],a.by_binding[binding],a.host_states[binding]=nil,nil,nil
  end
end
function H.occupied(id) return occupied(id) end
function H.sleep(i)
  G.clear_selection(i)
  local p=game.get_player(i);if valid(p) then E.clear(p) end
end
function H.abandon(e)
  detach_local(e.player_index);st().last_notice[e.player_index]=nil
  if storage.pnuc_casualties then storage.pnuc_casualties[e.player_index]=nil end
end
function H.repair(event)
  local v=st().visits[event.player_index];local b=v and get(v.id);local r=v and st().rooms[v.id]
  if b and b.fusion and r then
    local hit=G.target(r,event.entity)
    if hit then Magnets.repaired(b.fusion,hit.key,event.entity) end
  end
end
function H.changed(e)
  local p=game.get_player(e.player_index)
  if valid(p) and p.connected and e.name==defines.events.on_player_joined_game then E.rejoin(p) end
  local v=st().visits[e.player_index];local b=v and get(v.id)
  if v and (not valid(p) or not b or not H.access(p,b)) then H.sleep(e.player_index);close_tools(p) elseif v then tools(p,st().rooms[v.id]) end
end
local function fission_sound(b,path,volume)
  local e=b.entity
  e.surface.play_sound{path=path,position=e.position,volume_modifier=volume*.90}
  for index,v in pairs(st().visits) do
    if v.id==e.unit_number then
      local p=game.get_player(index)
      if valid(p) and active(p,v.id) then p.play_sound{path=path,volume_modifier=volume} end
    end
  end
end
function H.start(b)
  if Z.start(b) then fission_sound(b,'pnuc-cherenkov',1) end
end
-- The stop edge is shared by the switch, protection and red-wire commands.
function Z.shutdown_sound(b) fission_sound(b,'pnuc-fission-stop',.86) end
-- Room surfaces are shared by distant plots. Dispatch only to actual visitors.
local function listen(index,v,s,tick)
  if v.sound==s.serial and tick<(v.nextSound or 0) then return end
  local p=game.get_player(index)
  if valid(p) and active(p,v.id) then Audio.listen(p,v,s,tick) end
end
function H.fast(tick)
  Z.advance(tick)
  -- A normal reload may not fire on_configuration_changed.
  local a=storage.pnuc_external_bridge or st()
  local root=storage.pnuc_zones
  if root and root.detonations then
    local pending=root.detonations;root.detonations=nil
    for id,b in pairs(pending) do E.detonate(a,id,b) end
  end
  for index,v in pairs(a.visits) do local r=a.rooms[v.id]
    if v.state=='inside' and r and r.viewers~=0 and r.gallery==2 and not r.retired and valid(r.surface) then
      local b=get(v.id)
      if b and b.fusion and valid(b.entity) then
        local left=b.fusion.breach
        if left then
          local p=game.get_player(index)
          if valid(p) and active(p,v.id) then E.warn(p,v,r,left,tick) end
        else listen(index,v,b.fusion,tick) end
      end
      if b and valid(b.entity) and r.last~=tick then
        r.last=tick
        if b.fusion then G.fusion_frame(r,b,tick)
        elseif r.revision~=b.rev or tick%Z.period==0 or b.ignition and tick-b.ignition>=Z.first_light
          or b.afterglow and tick==b.afterglow-2*Z.period then G.refresh(r,b) end
        if r.move then G.motion(r,tick) end
      end
    end
  end
end
function H.tick()
  for index,v in pairs(st().visits) do
    local p=game.get_player(index);local b=get(v.id)
    if p and p.connected then if b and H.access(p,b) then tools(p,st().rooms[v.id]) else H.sleep(index);close_tools(p) end end
  end
end
function H.snapshot(index,id)
  local a=st();local v=a.visits[index];local r=a.rooms[id];local spr,lit={},{}
  if r then for i,h in ipairs(r.heads or {}) do if valid(h) then spr[i]=h.sprite end end;for i,o in ipairs(r.glows or {}) do lit[i]=valid(o) and o.visible end end
  return {binding=a.bindings[id],api_error=a.api_error,visit=v and {id=v.id,hall=v.hall,side=v.door_id,pending=v.state~='inside',visit_id=v.visit_id},
    room=r and {count=r.count,retired=r.retired,surface=valid(r.surface) and r.surface.index or nil,heads=spr,glow=r.level,lit=lit,half=r.half,x=r.x,y=r.y,crew=r.crew and #r.crew}}
end

local function bound_host(ctx)
  local a=st();local b=ctx.host_unit and get(ctx.host_unit)
  return b and valid(b.entity) and b.entity==ctx.host and a.bindings[ctx.host_unit]==ctx.binding_id and b or nil
end
local function same_room(r,ctx)
  return r and r.id==ctx.host_unit and r.binding_id==ctx.binding_id and r.room_id==ctx.room_id
    and valid(r.surface) and r.surface==ctx.surface and ctx.origin and r.x==ctx.origin.x and r.y==ctx.origin.y
end
local function callback_prepare(ctx)
  if not ctx.approved_cleanup_entities then return {ok=false,code='unsupported-api'} end
  local b=bound_host(ctx)
  local p=game.get_player(ctx.player_index)
  if not(b and valid(b.entity) and p and p.force==b.entity.force) or b.fusion and b.fusion.breach then return {ok=false,code='entry-denied'} end
  local a=st();local old=a.reservations[ctx.visit_id];local last=a.last_notice[p.index]
  if last and last.id>=ctx.visit_id then return {ok=false,code='stale-visit'} end
  if old then return {ok=old.binding==ctx.binding_id and old.player==p.index and old.unit==ctx.host_unit} end
  a.reservations[ctx.visit_id]={binding=ctx.binding_id,player=ctx.player_index,unit=b.entity.unit_number};mineable(b);return {ok=true}
end
local function callback_build(ctx)
  local b=bound_host(ctx)
  if not(b and valid(ctx.surface) and ctx.origin) then return {ok=false,code='invalid-host'} end
  local a=st();local r=a.rooms[b.entity.unit_number]
  if r then
    local complete=same_room(r,ctx) and not r.building and not r.failed and not r.retired
    return {ok=complete==true,code=complete and 'already-built' or 'room-conflict'}
  end
  r={id=b.entity.unit_number,room_id=ctx.room_id,binding_id=ctx.binding_id,surface=ctx.surface,outside=b.entity.surface.index,count=0,
    x=ctx.origin.x,y=ctx.origin.y,draws={}}
  r.building=true;a.rooms[r.id]=r
  local ok,err=pcall(G.build,r,b)
  r.building=nil
  if not ok then
    -- Keep the partial construction ledger for Factorissimo's inspected cleanup.
    r.failed=true
    log('Nuclear gallery construction failed for '..r.id..': '..tostring(err))
    return {ok=false,code='build-failed'}
  end
  return {ok=true}
end
local function apply_counts(a,key,snapshot,r)
  local previous=a.host_states[key]
  if not previous or snapshot.revision>=previous.revision then
    a.host_states[key]={revision=snapshot.revision,occupants=snapshot.occupants,reservations=snapshot.reservations}
    if r and r.binding_id==key then
      r.count,r.viewers=snapshot.occupants,snapshot.viewers
      if r.viewers==0 and r.tier==4 then G.sleep(r) end
    end
  end
end
local function callback_visit(snapshot)
  local a=st();local id=a.by_binding[snapshot.binding_id] or snapshot.host_unit;local b=id and get(id);local r=id and a.rooms[id]
  local key,index,event=snapshot.binding_id,snapshot.player_index,snapshot.event
  local v=a.visits[index]
  if a.by_binding[key] then apply_counts(a,key,snapshot,r) end
  -- A refused passage leaves its source visit active. Do not advance the
  -- player's notice watermark beyond that still-current visit.
  local refused_passage=event=='aborted' and v and v.id~=id and v.visit_id<snapshot.visit_id
  for visit_id,ticket in pairs(a.reservations) do
    if ticket.binding==key and ticket.player==index and visit_id<=snapshot.visit_id then a.reservations[visit_id]=nil end
  end
  if refused_passage then
    if b and valid(b.entity) then mineable(b) end
    local viewer=Z.players()[index];if viewer and viewer.id==v.id then viewer.note={'pnuc-bridge.passage-failed'} end
    return {ok=true}
  end
  local matches=v and v.binding_id==key and v.visit_id==snapshot.visit_id
  local last=a.last_notice[index]
  if last and (last.id>snapshot.visit_id or last.id==snapshot.visit_id and last.rev>=snapshot.revision)
    or v and (v.visit_id>snapshot.visit_id or matches and v.revision>snapshot.revision) then
    if b and valid(b.entity) then mineable(b) end
    return {ok=true}
  end
  if event=='passage-failed' then
    local viewer=Z.players()[index]
    if matches and viewer and viewer.id==id then viewer.note={'pnuc-bridge.passage-failed'} end
  elseif event=='entered' or event=='resumed' then
    if not(b and valid(b.entity) and r and not r.failed and not r.building and not r.retired
      and r.room_id==snapshot.room_id and r.binding_id==key and valid(r.surface)) then return {ok=false,code='room-unavailable'} end
    if v and not matches then detach_local(index) end
    a.visits[index]={id=id,binding_id=key,room_id=snapshot.room_id,visit_id=snapshot.visit_id,state='inside',revision=snapshot.revision,
      body=snapshot.body,body_unit=snapshot.body and snapshot.body.unit_number,force=b.entity.force.index,restricted=snapshot.restricted,hall=r.surface.index,door_id=snapshot.door_id}
    local p=game.get_player(index);if p and p.connected then
      if event=='entered' and p.opened==b.entity then p.opened=nil end
      if b.fusion then
        local visit=a.visits[index]
        visit.sound=b.fusion.serial
        visit.prior_zoom=matches and v.prior_zoom or p.zoom
        if event=='entered' then
          local screen=p.display_resolution
          p.zoom=math.max(.32,math.min(1.65,screen.height/1510,(screen.width-660*p.display_scale)/970,screen.width/1240))
        end
      end
      tools(p,r)
    end
    G.refresh(r,b)
  elseif event=='suspended' or event=='recovery-pending' then
    if matches and v.revision<=snapshot.revision then v.state=event=='suspended' and 'suspended' or 'pending';v.revision=snapshot.revision;H.sleep(index) end
  elseif event=='aborted' or event=='left' then
    if event=='aborted' and (not v or matches) then
      local viewer=Z.players()[index]
      local message={'pnuc-bridge.'..hall_code(snapshot.code)}
      if viewer and viewer.id==id then viewer.note=message;viewer.pending=nil
      else local p=game.get_player(index);if p then p.print(message) end end
    end
    if matches and v.revision<=snapshot.revision then detach_local(index) end
  end
  if b and valid(b.entity) then mineable(b) end
  if game.get_player(index) then a.last_notice[index]={id=snapshot.visit_id,rev=snapshot.revision} end
  return {ok=true}
end

-- Configuration reconciliation is initiated here, never by calling back into
-- the service from its notification. A failed read cannot release a mining lock.
function H.bootstrap(hosts)
  local a=st();local available=api()~=nil
  if available then register_kinds() end
  if hosts then
    for _,e in ipairs(hosts) do H.bind(e,available) end
  else
    local names={};for _,name in ipairs(shells) do if prototypes.entity[name] then names[#names+1]=name end end
    for _,surface in pairs(game.surfaces) do
      for _,e in ipairs(surface.find_entities_filtered{name=names}) do H.bind(e,available) end
    end
  end
  local root=storage.pnuc_zones
  if root then
    root.modulated=nil
    for id,b in pairs(root.helions or {}) do
      if valid(b.entity) then
        Z.mineable(b) -- includes hosts already registered in an older save
        if not b.fusion.magnets then Magnets.update(b.fusion) end
        local r=a.rooms[id];if r then G.refit(r,b) end
      end
    end
  end
  if not available then return end
  local states,players,needed={},{},{}
  for _,ticket in pairs(a.reservations) do players[ticket.player]=true;needed[ticket.binding]=true end
  for index,v in pairs(a.visits) do players[index]=true;needed[v.binding_id]=true end
  for _,r in pairs(a.rooms) do needed[r.binding_id]=true end
  for key,s in pairs(a.host_states) do if s.occupants+s.reservations>0 then needed[key]=true end end
  for key in pairs(needed) do
    local ok,snapshot=pcall(remote.call,API,'get_host_state',{binding_id=key})
    if ok and snapshot then states[key]=snapshot;apply_counts(a,key,snapshot,a.rooms[a.by_binding[key]]) end
  end
  local tickets={}
  for visit_id,ticket in pairs(a.reservations) do
    local list=tickets[ticket.player] or {}
    list[visit_id]=ticket.binding
    tickets[ticket.player]=list
  end
  for index in pairs(players) do
    local ok,current=pcall(remote.call,API,'get_visit',{player_index=index})
    if ok then
      local old=a.visits[index]
      if old and states[old.binding_id] and (not current or old.visit_id~=current.visit_id or old.binding_id~=current.binding_id) then detach_local(index) end
      local key=current and current.binding_id;local unit=key and a.by_binding[key];local r=unit and a.rooms[unit]
      if r and states[key] and r.room_id==current.room_id then
        local p=game.get_player(index)
        if current.active and p and p.character then
          a.visits[index]={id=unit,binding_id=key,room_id=r.room_id,visit_id=current.visit_id,state='inside',revision=states[key].revision,
            body=p.character,body_unit=p.character.unit_number,force=p.force.index,restricted=p.permission_group,hall=r.surface.index,door_id=current.door_id,
            prior_zoom=old and old.prior_zoom}
        elseif old and old==a.visits[index] then old.state='suspended';H.sleep(index) end
      end
      for visit_id,binding in pairs(tickets[index] or {}) do
        if states[binding] and (not current or current.visit_id~=visit_id or current.state=='inside') then a.reservations[visit_id]=nil end
      end
    end
  end
  for key in pairs(states) do local b=get(a.by_binding[key]);if b and valid(b.entity) then mineable(b) end end
end

local function callback_inspect(ctx)
  local r=st().rooms[ctx.host_unit]
  if not same_room(r,ctx) or r.building then return {ok=false,code='room-unavailable'} end
  return G.manifest(r)
end
local function callback_clear(ctx)
  local a=st();local id=ctx.host_unit;local r=a.rooms[id]
  if not r then return {ok=true} end -- Nothing to erase, including on duplicate delivery.
  if not same_room(r,ctx) or r.building then return {ok=false,code='cleanup-blocked'} end
  local owned=G.entities(r)
  if type(ctx.entities)~='table' or #ctx.entities~=#owned then return {ok=false,code='cleanup-blocked'} end
  local approved={};for _,e in ipairs(ctx.entities) do if not valid(e) then return {ok=false,code='cleanup-blocked'} end;approved[e.unit_number]=e end
  for _,e in ipairs(owned) do if approved[e.unit_number]~=e then return {ok=false,code='cleanup-blocked'} end end
  r.retired=true
  if not G.erase(r,ctx.entities) then return {ok=false,code='cleanup-blocked'} end
  a.rooms[id]=nil
  if a.bindings[id]==ctx.binding_id then a.bindings[id]=nil end
  a.by_binding[ctx.binding_id]=nil;a.host_states[ctx.binding_id]=nil
  return {ok=true}
end
-- A repeated script_raised_revive must not turn a live hall back into a pit.
local function registered_helion(entity)
  if not (valid(entity) and entity.name==Z.helion) then return false end
  local b=Z.get(entity.unit_number)
  return b~=nil and b.entity==entity and b.fusion~=nil
end
remote.add_interface(CALLBACKS,{registered_helion=registered_helion,
  prepare_entry=callback_prepare,build_room=callback_build,visit_changed=callback_visit,
  inspect_cleanup=callback_inspect,clear_room=callback_clear})
return H
