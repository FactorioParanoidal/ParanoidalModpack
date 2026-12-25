local M=require('__Paranoidal-Nuclear__.controls.zone-model')
local T=require('__Paranoidal-Nuclear__.controls.thermal')
local Helion=require('__Paranoidal-Nuclear__.controls.helion-reactor')
local Wire=require('__Paranoidal-Nuclear__.controls.instrumentation')
local Z={tiers={[Helion.name]=4},names=M.names,period=15,first_light=240,full_light=270,helion=Helion.name}
for name,t in pairs(M.tiers) do Z.tiers[name]=t end
local tag='pnuc-zone'
local function state()
  storage.pnuc_zones=storage.pnuc_zones or {units={},registrations={},players={}}
  return storage.pnuc_zones
end
function Z.players() return state().players end
function Z.get(id) return storage.pnuc_zones and storage.pnuc_zones.units[id] end
function Z.mineable(b)
  if b.fusion then
    -- Older visits may still have a saved true flag. Never restore it.
    b.original_minable=nil;b.entity.minable_flag=false
    if b.entity.to_be_deconstructed() then b.entity.cancel_deconstruction(b.entity.force) end
  elseif b.hall_occupied then
    if b.original_minable==nil then b.original_minable=b.entity.minable_flag end
    b.entity.minable_flag=false
  elseif b.original_minable~=nil then b.entity.minable_flag=b.original_minable;b.original_minable=nil end
end
local colors={cold={.045,.055,.07},normal={.11,.65,1},warning={1,.68,.04},trip={1,.12,.04}}
local function lamps(b)
  local code='warning'
  if b.reason=='trip' then code='trip'
  elseif b.reason=='fuel' or b.reason=='standby' then code='cold'
  elseif b.reason=='running' or b.reason=='regulating' then code='normal' end
  if b.lamp_state==code then return end
  if b.lamps then
    for _,pair in ipairs(b.lamps) do
      if not (pair.lamp.valid and pair.halo.valid) then
        for _,old in ipairs(b.lamps) do
          for _,draw in pairs(old) do if draw.valid then draw.destroy() end end
        end
        b.lamps=nil;break
      end
    end
  end
  if not b.lamps then
    b.lamps={};local e=b.entity
    for _,sign in ipairs({-1,1}) do
      local target={entity=e,offset={0,sign*(b.tier+.98)}}
      local base=rendering.draw_circle{surface=e.surface,target=target,radius=.29,filled=true,color={.08,.1,.11}}
      local lamp=rendering.draw_circle{surface=e.surface,target=target,radius=.21,filled=true,color=colors[code]}
      local halo=rendering.draw_light{surface=e.surface,target=target,sprite='utility/light_medium',scale=.42,
        minimum_darkness=0,intensity=.86,color=colors[code]}
      b.lamps[#b.lamps+1]={base=base,lamp=lamp,halo=halo}
    end
  end
  for _,pair in ipairs(b.lamps) do
    pair.lamp.color=colors[code];pair.halo.color=colors[code];pair.halo.visible=code~='cold'
  end
  b.lamp_state=code
end
local function interlock(b)
  if b.config.trip then return 'trip' end
  if b.wireStop then return 'disabled' end
  if b.config.duty==0 then return 'empty' end
  local why=T.block(b)
  return why=='external' and 'disabled' or why
end
local function schedule(b)
  local c=b.config
  local stop=b.stopped or b.ignition or interlock(b)
  T.drive(b,stop and 0 or c.duty,c.boost,c.saving)
end
local function stop(b,reason)
  local was_on=not b.stopped
  local root=state()
  if root.starting then root.starting[b.entity.unit_number]=nil end
  b.stopped=true;b.ignition=nil;b.afterglow=nil
  b.reason=reason or 'standby'
  schedule(b)
  if was_on and Z.shutdown_sound then Z.shutdown_sound(b) end
end
local function install(b,s)
  b.settings=M.settings(s);b.layout=b.settings.layout;b.config=M.evaluate(b.settings);b.rev=b.rev+1
  b.stock=M.remaining(b.settings);b.set=b.nominal*b.config.output*(1+b.entity.neighbour_bonus)
  if b.config.duty==0 then b.afterglow=nil end
  if b.config.trip then return stop(b,'trip') end
  schedule(b)
end
function Z.add(e,tags,source)
  local t=Z.tiers[e.name];if not t then return end
  local id=e.unit_number;local root=state()
  local b=root.units[id]
  if not b then
    b={entity=e,tier=t,rev=0,heat=0,temperature=e.temperature,stopped=true,reason='standby'}
    root.units[id]=b;root.registrations[script.register_on_object_destroyed(e)]=id
  end
  b.nominal=e.prototype.get_max_energy_usage(e.quality)*60/1e6
  if t==4 then
    Helion.attach(b,source and source.settings or type(tags)=='table' and tags[Helion.tag],source)
    Z.mineable(b)
    return b
  end
  local saved=source and source.settings or type(tags)=='table' and tags[tag] or b.settings
  if source and source.paused and e.disabled_by_script then b.paused=true end
  install(b,M.valid(saved,t) and saved or M.default(t))
  return b
end
function Z.destroyed(event)
  local root=storage.pnuc_zones;if not root then return end
  local id=root.registrations[event.registration_number]
  if id then
    local b=root.units[id]
    if b and b.transmitter and b.transmitter.valid then b.transmitter.destroy() end
    root.registrations[event.registration_number]=nil;root.units[id]=nil
    if root.starting then root.starting[id]=nil end
    if root.burning then root.burning[id]=nil end
    if root.helions then root.helions[id]=nil end
  end
  return id
end
function Z.apply(b,s,revision)
  if not (b and b.entity.valid and b.rev==revision) then return false end
  if b.fusion then return Helion.apply(b,s) end
  if not M.valid(s,b.tier) then return false end
  install(b,s)
  return true
end
function Z.copy(event)
  local a,z=event.source,event.destination
  if a.valid and z.valid and a.name==z.name and Z.tiers[a.name] and a.force==z.force then
    local source,b=Z.get(a.unit_number),Z.get(z.unit_number)
    if source and b then Z.apply(b,source.settings,b.rev) end
  end
end
-- RSC runs first and turns a blueprint of a complete host into a new site.
local function same_host(source,def)
  return def and source.valid and (source.name==def.name or
    source.name==Helion.name and def.name=='rsc-silo-stage1-helion')
end
function Z.blueprint(event)
  local target=event.record
  local stack=event.stack
  if not (target and target.valid) and stack and stack.valid and stack.valid_for_read and stack.is_blueprint then target=stack end
  if not (target and target.valid and target.is_blueprint_setup()) then return end
  local defs={}
  for _,d in ipairs(target.get_blueprint_entities() or {}) do defs[d.entity_number]=d end
  local originals=event.mapping.get();local ox,oy
  for i,source in pairs(originals) do
    local d=defs[i]
    if same_host(source,d) then
      local dx,dy=source.position.x-d.position.x,source.position.y-d.position.y
      if ox and (math.abs(dx-ox)>.001 or math.abs(dy-oy)>.001) then return end
      ox,oy=dx,dy
    end
  end
  for i,source in pairs(originals) do
    local def=defs[i]
    if same_host(source,def) and Z.tiers[source.name] and source.quality.name==(def.quality or 'normal') then
      local b=Z.get(source.unit_number)
      if b and b.fusion then target.set_blueprint_entity_tag(i,Helion.tag,b.settings)
      elseif b then target.set_blueprint_entity_tag(i,tag,M.settings(b.settings)) end
    end
  end
end
function Z.stop(b)
  if b.stopped then return end
  stop(b)
end
function Z.start(b)
  if not b.stopped then return false end
  local why=interlock(b)
  if why then b.reason=why;return false end
  b.stopped=nil;b.ignition=game.tick;b.reason='ignition'
  T.drive(b,0)
  local root=state();root.starting=root.starting or {};root.starting[b.entity.unit_number]=b
  return true
end
-- Time the release from the button press, even if everyone has left the room.
function Z.advance(tick)
  local root=storage.pnuc_zones;if not root then return end
  T.advance(root,tick)
  Helion.tick(root,tick)
  local pending=root.starting;if not pending then return end
  for id,b in pairs(pending) do
    if not b.entity.valid then pending[id]=nil
    elseif tick-b.ignition>=Z.full_light then
      local why=interlock(b)
      if why then stop(b,why) else
        pending[id]=nil;b.ignition=nil;b.reason='running'
        b.afterglow=tick+2*Z.period
        schedule(b)
      end
    end
  end
  if not next(pending) then root.starting=nil end
end
local function sample(b,tick)
  local e,c=b.entity,b.config
  T.meter(b,tick,Z.period)
  b.temperature=e.temperature;b.set=b.nominal*c.output*(1+e.neighbour_bonus)
  local why=interlock(b)
  if b.ignition and why then stop(b,why) end
  if b.stopped or b.ignition or why then
    T.drive(b,0);b.reason=why or (b.ignition and 'ignition' or 'standby')
  else
    T.drive(b,c.duty,c.boost,c.saving)
    if c.worst>.93 then b.reason='limited'
    elseif c.hot>0 then b.reason='hot'
    elseif b.atLimit or b.temperature>=e.prototype.heat_buffer_prototype.max_temperature-.01 then b.reason='buffer'
    else b.reason='running' end
  end
  lamps(b)
end
function Z.tick(tick)
  local root=storage.pnuc_zones;if not root then return end
  for _,b in pairs(root.units) do if b.entity.valid then
    Wire.read(b,Z)
    if not b.fusion then sample(b,tick) end
    Wire.publish(b)
  end end
end
return Z
