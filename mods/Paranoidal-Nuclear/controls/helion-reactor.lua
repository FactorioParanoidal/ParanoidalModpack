-- Physical adapter: one model per host, independent of gallery occupancy.
local F=require('__Paranoidal-Nuclear__.controls.helion-model')
local M=require('__Paranoidal-Nuclear__.controls.helion-magnets')
local T=require('__Paranoidal-Nuclear__.controls.thermal')
local R={name=F.name,tag='pnuc-helion'}
local colors={cold={.20,.32,.41},charge={.79,.44,1},burn={.11,.88,1},lock={.88,.97,1},
  surge={1,.47,.86},warning={1,.55,.09},trip={1,.15,.06}}
local function signal(b)
  local s=b.fusion
  local code=s.breach and (s.breach%30<15 and 'trip' or 'warning') or s.trip and 'trip'
    or (s.warning or b.block) and 'warning' or s.stage=='surge' and 'surge'
    or s.stage=='resonance' and 'lock' or s.lit and 'burn' or s.on and not b.block and 'charge' or 'cold'
  if b.signal==code and b.indicators[1].valid and b.indicators[2].valid and b.pilot.valid then return end
  local e=b.entity;local color=colors[code]
  b.indicators=b.indicators or {}
  for i=1,2 do
    local o=b.indicators[i]
    if o and o.valid then o.color=color else
      b.indicators[i]=rendering.draw_circle{surface=e.surface,target={entity=e,offset={0,i==1 and -3.76 or 3.76}},
        radius=.16,filled=true,color=color}
    end
  end
  if not (b.pilot and b.pilot.valid) then
    b.pilot=rendering.draw_light{surface=e.surface,sprite='utility/light_medium',target={entity=e,offset={-1.16,-.32}},
      minimum_darkness=0,scale=1.04,intensity=.82,color=color}
  end
  b.pilot.color=color;b.pilot.visible=code~='cold'
  b.signal=code
end
function R.attach(b,saved,source)
  local e=b.entity
  if not b.fusion then
    b.fusion=F.new();b.settings=F.clean(saved) or F.preset();b.rev=1
    b.fuelMW=0;b.history={}
    if source and source.paused and e.disabled_by_script then b.paused=true end
    T.drive(b,0)
  end
  local root=storage.pnuc_zones
  root.helions=root.helions or {};root.helions[e.unit_number]=b
  signal(b)
end
function R.apply(b,p)
  local clean=F.clean(p);if not clean or b.fusion.breach then return false end
  F.retune(b.fusion,b.settings,clean)
  b.settings=clean;b.rev=b.rev+1;return true
end
function R.yield_text(b)
  return b.fuelMW>.01 and string.format('%.2f',b.heat/b.fuelMW) or '—'
end
function R.stage(b)
  local s=b.fusion
  if s.on or s.trip or s.stage=='coast' then return s.stage end
  return T.block(b) or 'off'
end
function R.command(b,op)
  local s=b.fusion
  if s.breach then return 'breach' end
  if op=='start' then
    if s.on or s.trip or b.wireStop then return end
    local why=T.block(b)
    if why then s.stage=why;return why end
    F.start(s);b.block=nil
  elseif op=='stop' and s.on then
    F.stop(s);b.block=nil;T.drive(b,0)
  elseif op=='reset' then
    if not F.reset(s) then return 'cooldown' end
    b.tripLog=nil
  end
  signal(b)
end
function R.tick(root,tick)
  if tick%F.period~=0 or not root.helions then return end
  for id,b in pairs(root.helions) do
    local e,s=b.entity,b.fusion
    if e.valid then
      M.collect(s)
      if s.travel then F.advance_controls(s,b.settings) end
    end
    if not e.valid then root.helions[id]=nil
    -- The plasma can settle long before an overheated liner has cooled.
    -- Keep cooling even when the hall is empty or a hot save is resumed.
    elseif s.on or s.coast<F.settle or s.wall>0 then
      T.meter(b,tick,F.period)
      local running,alarm=s.on,s.breach
      b.block=running and T.block(b) or nil
      F.step(s,s.actual or b.settings,b.block)
      if s.breach then
        if not alarm then
          -- No mining/deconstruction escape during the five second countdown.
          e.minable_flag=false;e.destructible=false
          if e.to_be_deconstructed() then e.cancel_deconstruction(e.force) end
        end
        if s.breach==0 then
          root.detonations=root.detonations or {};root.detonations[id]=b
        end
      elseif running and s.trip then
        local v=s.trip=='wall' and s.wall or s.trip=='rupture' and s.margin or s.bus
        b.tripLog={age=s.age,value=v,heat=b.heat}
      end
      T.drive(b,b.block and 0 or s.duty,s.gain)
      signal(b)
    elseif tick%60==0 then T.drive(b,0) end
  end
end
return R
