-- Six instruments driving the same real N/P inputs. Selecting an instrument
-- must NEVER send setpoints to unattended vessels. Its transient controls live
-- on the host, not in the 18 numbers that cross a wire, memory or blueprint.
local F=require('__Paranoidal-Nuclear__.controls.helion-model')
local T={setting='pnuc-helion-torus'}
local min,max,floor=math.min,math.max,math.floor
local function round(x) return floor(x+.5) end
local function limit(x) return min(F.maximum,max(0,round(x))) end
local defaults={
  beat={cw=24,ccw=52},stellarator={turns=3,passes=8,seam=84},
  heart={width=110},lens={},storm={links=0,route=1},corona={level=42,returning=18,flow=0}
}
function T.mode()
  -- Read on the existing display/interaction cadence; no extra map sweep or
  -- cached setting to go stale across a join, configuration change or reload.
  local choice=settings and settings.global[T.setting]
  return choice and defaults[choice.value] and choice.value or nil
end
function T.store(b,mode,d)
  b.tuners=b.tuners or {};b.tuners[mode]=d
end
-- The two panel needles already measure the signed error at the actuators.
-- A sample taken during spin-up therefore goes out of tune as the gas heats.
function T.sample(b)
  local s=b.fusion;local p=s.actual or b.settings
  if not s.on or s.waiting or b.block or s.age<1 or s.breach then return end
  return p.freq-100*s.beat,(p.phase-100*s.phaseError)%100
end
function T.clock(tick) return tick%240/240 end

-- A field line advances 'turns' ports on each circuit. The first time it
-- reaches the adjacent port gives the phase of the return winding. If the
-- ports split into disjoint loops there is no return signal to drive N.
function T.winding(d)
  local n=d.passes
  for i=1,n do
    local port=i*d.turns%n
    if port==1 then return n,(round(100*i/n)+d.seam)%100 end
    if port==0 then return i end
  end
end
local function stellarator(d)
  local count,phase=T.winding(d)
  return phase and round(100*d.turns/d.passes) or 0,phase or d.seam
end

-- Each row is a closed patch cord, not a random roll. The six buttons are
-- physical ports; the lamp at the last live port tells you which lead to fit.
local routes={{1,4,2,6,3,5},{3,6,5,1,4,2},{6,2,4,1,5,3},
              {2,5,1,3,6,4},{4,3,1,6,2,5},{5,2,3,4,6,1}}
function T.route(d) return routes[d.route] end
function T.outlet(d,port)
  local path=routes[d.route]
  for i=1,6 do if path[i]==port then return path[i%6+1],i<=d.links end end
end
local function relay(d,port,b)
  local freq,phase=T.sample(b)
  if not freq then return end
  if d.links==6 then
    -- Rearming the board is not itself an open-circuit command.
    d.links=0;d.route=d.route%#routes+1;d.miss=nil
    return b.settings.freq,b.settings.phase
  elseif port==routes[d.route][d.links+1] then
    d.links=d.links+1;d.miss=nil
  else
    d.links=max(0,d.links-1);d.miss=port
  end
  -- Each open gap delays the pulse and diverts part of the carrier. Closing
  -- the final link samples the running plasma once, NOT a permanent auto-lock.
  local gaps=6-d.links
  return freq*(1-gaps/14),(phase+gaps*7)%100
end

-- Pressure is a bounded charge/bleed experiment. Compute the closed-form
-- response only while observed, so an open valve has no background tick cost.
function T.pressure(d,tick)
  if d.flow==0 then return d.level end
  local target=d.flow>0 and F.maximum or 0
  return target+(d.level-target)*math.exp((d.since-tick)/300)
end
function T.wind(level,returning)
  return limit(level-returning^2/80),round(.23*level+.68*returning)%100
end
local function corona(d,key,tick)
  d.level=T.pressure(d,tick);d.since=tick
  if key=='fill' then d.flow=1 elseif key=='vent' then d.flow=-1 elseif key=='seal' then d.flow=0 end
  if d.flow==0 then return T.wind(d.level,d.returning) end
end

-- Travel of the pole pairs is coupled: moving the vertical pair induces a
-- transverse field, and vice versa. A tangential correction cancels the skew.
local poles={north={1,2},east={2,-1},south={-1,-2},west={-2,1}}
local bounds={beat={cw={0,125},ccw={0,125}},stellarator={turns={1,8},passes={3,9},seam={0,99}},
              heart={width={6,125}},corona={returning={0,80}}}
function T.range(mode,key) return bounds[mode] and bounds[mode][key] end
local function mix(d)
  -- Common mode sets the carrier; differential mode moves the nodes.
  return round((d.cw+d.ccw)*.5),(50+d.cw-d.ccw)%100
end
function T.pulse(width) return round(5700/(width+40)) end

-- Memory, blueprints, a second console and the wire all store physical N/P,
-- not a puzzle solution. On a mismatch, fit the *command*, never the unknown
-- natural frequency. Keep approximate fits visibly separate from live values.
local function project(mode,f,a)
  if mode=='beat' then
    local reach=2*min(f,F.maximum-f)
    local delta=min(reach,max(-reach,a-50))
    local d={cw=f+floor(delta/2),ccw=f+floor(-delta/2)}
    d.freq,d.phase=mix(d);return d
  elseif mode=='stellarator' then
    local d,trial,score={},{seam=0},math.huge
    for n=3,9 do
      trial.passes=n
      for k=1,8 do
        trial.turns=k
        local freq,phase=stellarator(trial);freq=limit(freq)
        local error=math.abs(freq-f)
        if error<score then
          score=error;d.turns=k;d.passes=n;d.seam=(a-phase)%100;d.freq=freq;d.phase=a
        end
      end
    end
    return d
  elseif mode=='heart' then
    local width=max(6,limit(5700/max(1,f)-40))
    return {width=width,freq=T.pulse(width),phase=a}
  elseif mode=='corona' then
    local d,score={flow=0},math.huge
    for r=0,80 do
      local level=min(F.maximum,f+r*r/80)
      local freq,phase=T.wind(level,r)
      local error=3*math.abs(freq-f)+math.abs((phase-a+50)%100-50)
      if error<score then
        score=error;d.returning=r;d.level=level;d.freq=freq;d.phase=phase
        if error==0 then break end
      end
    end
    return d
  end
  return defaults[mode]
end
-- Read-only last fit per instrument. This is just arithmetic memoization:
-- no host references, no writes on look, no dependence on viewing order.
local fitted={}
function T.dials(b,mode)
  local saved=b.tuners and b.tuners[mode];local p=b.settings
  if saved and saved.freq==p.freq and saved.phase==p.phase then return saved end
  if not defaults[mode] or mode=='lens' or mode=='storm' or p.freq==38 and p.phase==22 then return defaults[mode] end
  local fit=fitted[mode]
  if not fit or fit.freq~=p.freq or fit.phase~=p.phase then
    fit={freq=p.freq,phase=p.phase,dials=project(mode,p.freq,p.phase%100)};fitted[mode]=fit
  end
  return fit.dials
end
local function drive(mode,d,key,b,tick,fine)
  local p=b.settings
  if mode=='beat' then
    return mix(d)
  elseif mode=='stellarator' then
    return stellarator(d)
  elseif mode=='heart' then
    local phase=p.phase
    if key=='strike' then phase=round(100*T.clock(tick))%100
    elseif key=='early' then phase=(phase-1)%100
    elseif key=='late' then phase=(phase+1)%100
    elseif key~='width' then return end
    return key=='width' and T.pulse(d.width) or p.freq,phase
  elseif mode=='lens' then
    local delta=poles[key];if not delta then return end
    local step=fine and 1 or 4
    return p.freq+step*delta[1],(p.phase+step*delta[2])%100
  elseif mode=='storm' then
    if type(key)=='number' and key%1==0 and key>=1 and key<=6 then return relay(d,key,b) end
  elseif mode=='corona' then
    if key=='fill' or key=='seal' or key=='vent' or key=='returning' then return corona(d,key,tick) end
  end
end
-- Stage edits before the usual revision check. The panel only commits the
-- corresponding dial positions after Z.apply accepts the entire command.
function T.adjust(b,mode,key,value,tick,fine)
  local old=T.dials(b,mode);if not old then return end
  local d={};for k,v in pairs(old) do d[k]=v end
  local range=T.range(mode,key)
  if range then
    if type(value)~='number' or value%1~=0 or value<range[1] or value>range[2] then return end
    d[key]=value
  elseif mode=='beat' or mode=='stellarator' then return end
  local freq,phase=drive(mode,d,key,b,tick,fine)
  local target=F.clean(b.settings)
  if freq then
    target.freq=limit(freq)
    local angle=round(phase)%100
    if angle~=target.phase%100 then target.phase=angle end
  elseif mode~='corona' or d.flow==0 then return end
  d.freq,d.phase=target.freq,target.phase
  return target,d
end
return T
