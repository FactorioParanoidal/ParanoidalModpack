-- Red: edge commands + change-driven setpoints. Green: gross generation and
-- condition reports. All changes go through the same revision and stock checks
-- as an operator's edits; no circuit ever reads a player's memory slots.
local F=require('__Paranoidal-Nuclear__.controls.helion-model')
local R=require('__Paranoidal-Nuclear__.controls.helion-reactor')
local M=require('__Paranoidal-Nuclear__.controls.zone-model')
local Magnets=require('__Paranoidal-Nuclear__.controls.helion-magnets')
local W={}
local modes={'auto','economy','manual'}
local plans={'factory','power','economical'}
local keys={}
for i=1,18 do keys[i]=string.char(64+i) end
local function valid(n) return n and n>=1 and n<=101 end
local function controls(b,q,old,apply)
  local next
  if b.fusion then
    for i,k in ipairs(F.keys) do
      local v=q[keys[i]]
      if v and v~=old[keys[i]] then
        if v<1 or v>F.maximum+1 then return false end
        next=next or F.clean(b.settings);next[k]=v-1
      end
    end
  else
    local function draft() next=next or M.settings(b.settings);return next end
    if q.H and q.H~=old.H then
      if not plans[q.H] then return false end
      next=M.program(b,plans[q.H]);if not next then return false end
    end
    if q.A and q.A~=old.A then
      local mode=modes[q.A];if not mode then return false end
      local s=draft()
      if mode=='manual' and s.mode~='manual' then s.depth=M.evaluate(s).depth end
      s.mode=mode
    end
    for i=1,3 do
      local key=keys[i+1];local v=q[key]
      if v and (v~=old[key] or q.A==3 and old.A~=3) then
        if i>b.tier or not valid(v) or draft().mode~='manual' then return false end
        next.depth[i]=v-1
      end
    end
    if (q.E or q.F or q.G) and (q.E~=old.E or q.F~=old.F or q.G~=old.G) then
      local t=draft().layout
      if not t[q.E] or (q.G and q.F) then return false end
      if q.G and t[q.G] then t[q.E],t[q.G]=t[q.G],t[q.E]
      elseif M.roles[q.F] then t[q.E]=M.roles[q.F]
      else return false end
    end
    for i=9,18 do if q[keys[i]] then return false end end
  end
  return not next or apply(b,next,b.rev)
end
local function positive(v) return v and v>0 or false end
local function input(e)
  local red=defines.wire_connector_id.circuit_red
  local port=e.get_wire_connector(red,false)
  if not port or port.real_connection_count==0 then return end
  local q={}
  local behavior=e.get_control_behavior()
  -- Native fuel readout is an item, never a command. A manually reassigned
  -- native thermometer can however occupy a command letter: reserve that line.
  local thermal=behavior and behavior.read_temperature and behavior.temperature_signal
  local reserved=thermal and thermal.type=='virtual' and thermal.name
  for _,row in pairs(e.get_signals(red) or {}) do
    local sig=row.signal
    if sig.type=='virtual' and (not sig.quality or sig.quality=='normal') and sig.name~=reserved and row.count~=0 then
      local key=string.match(sig.name,'^signal%-([A-R])$')
      if key then q[key]=row.count
      elseif sig.name=='signal-red' then q.stop=row.count
      elseif sig.name=='signal-green' then q.start=row.count
      elseif sig.name=='signal-yellow' then q.reset=row.count end
    end
  end
  return q
end
function W.read(b,zone)
  local s=b.fusion
  if s and s.breach then return end
  local q=input(b.entity)
  if not q then
    -- Preserve the start/reset edge memory across a broken cable. A held
    -- command isn't a new pulse simply because someone reconnected the pole.
    b.wireStop=nil;b.wireError=nil;b.inputs=nil;b.beforeReject=nil;return
  end
  local old=b.inputs or {};b.inputs=q
  local start,reset=positive(q.start),positive(q.reset)
  local ignite,ack=start and not b.startHigh,reset and not b.resetHigh
  b.startHigh,b.resetHigh=start,reset
  b.wireStop=positive(q.stop) or nil
  if b.wireStop then
    if s then R.command(b,'stop') else zone.stop(b) end
  end
  for i=1,18 do
    local k=keys[i]
    if q[k]~=old[k] then
      -- The sample is atomic. If one Helion letter was rejected, retry all
      -- pending changes against the last accepted settings, not the bad sample.
      -- Still use the last *observed* inputs for edges and held-signal dedup.
      local baseline=old
      if s and b.wireError then baseline=b.beforeReject or {} end
      b.wireError=not controls(b,q,baseline,zone.apply) or nil
      b.beforeReject=s and b.wireError and baseline or nil
      break
    end
  end
  if b.wireStop then return end
  if ack then
    if s then R.command(b,'reset') end
  elseif ignite and not b.wireError then
    if s then R.command(b,'start') else zone.start(b) end
  end
end
local alarm={gap=1,bus=2,warm=3,slip=4,starved=5}
local faults={rupture=2,wall=3,overload=4}
local function status(b)
  local s=b.fusion
  if s and s.breach then return 7,5 end
  if s and s.rupture then return 4,faults[s.hazard or 'rupture'] end
  if s and s.trip then return 5,faults[s.trip] end
  if not s and b.config.trip then return 5,1 end
  local blocked=s and (b.block or not s.on and R.stage(b)) or b.reason
  if blocked=='fuel' then return 6,6 end
  if blocked=='spent' then return 6,7 end
  if b.wireStop or blocked=='disabled' or blocked=='external' then return 6,8 end
  if blocked=='empty' then return 6,9 end
  if s then
    if not s.on then return s.stage=='coast' and 8 or 1,0 end
    return s.lit and 3 or 2,0
  end
  return b.stopped and 1 or b.ignition and 2 or 3,0
end
local function warning(b)
  local s=b.fusion
  if b.wireError then return 10 end
  if s and s.failed>0 then return 7 end
  if s and s.warning then return alarm[s.warning] end
  if s and s.loss>0 then return 6 end
  if not s and b.config.hot>0 then return 8 end
  if b.atLimit or b.entity.temperature>=b.entity.prototype.heat_buffer_prototype.max_temperature-.01 then return 9 end
  return 0
end
local function transmitter(b)
  local green=defines.wire_connector_id.circuit_green
  local e,o=b.entity,b.transmitter
  local port=e.get_wire_connector(green,false)
  if o and o.valid and (o.surface~=e.surface or o.force~=e.force or
      math.abs(o.position.x-e.position.x)>.01 or math.abs(o.position.y-e.position.y)>.01) then o.destroy() end
  local socket=o and o.valid and o.get_wire_connector(green,true)
  local linked=port and socket and port.is_connected_to(socket,defines.wire_origin.script)
  if not port or port.real_connection_count<=(linked and 1 or 0) then
    if socket then o.destroy() end
    b.transmitter=nil;b.readings=nil;return
  end
  if not socket then
    o=e.surface.create_entity{name='pnuc-meter',position=e.position,force=e.force,snap_to_grid=false,create_build_effect_smoke=false}
    if not o then return end
    o.operable=false;o.destructible=false;o.minable_flag=false;b.transmitter=o;b.readings=nil
    socket=o.get_wire_connector(green,true)
  end
  if not linked and not port.connect_to(socket,false,defines.wire_origin.script) then
    o.destroy();b.transmitter=nil;b.readings=nil;return
  end
  return o
end
function W.publish(b)
  local o=transmitter(b);if not o then return end
  local e,s=b.entity,b.fusion
  local state,fault=status(b);local burner=e.burner
  local row={state=state,fault=fault,warning=warning(b),temperature=math.floor(e.temperature),
    heat=math.floor(10*b.heat+.5),rate=math.floor(10*(b.fuelMW or 0)+.5),
    cell=math.ceil(burner.remaining_burning_fuel/1e6),fuel=burner.inventory.get_item_count()}
  if s then
    row.margin=math.floor(100*s.margin+.5);row.timer=s.breach or 0;row.broken=s.failed
    for i=1,16 do row['magnet-'..Magnets.number(i)]=math.ceil(s.magnets[i]) end
  end
  for key,val in pairs(row) do
    if not b.readings or b.readings[key]~=val then
      local behavior=o.get_or_create_control_behavior()
      local section=behavior.get_section(1) or behavior.add_section()
      local filters={}
      for name,count in pairs(row) do
        if count~=0 then filters[#filters+1]={value={type='virtual',name='pnuc-'..name,quality='normal'},min=count} end
      end
      section.filters=filters;b.readings=row;return
    end
  end
end
return W
