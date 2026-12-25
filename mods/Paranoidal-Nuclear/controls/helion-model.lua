-- Helion: dimensionless, deterministic game dynamics. One physical state per
-- host. No render, UI, inventory or sampling calls: observers never drive it.
local M=require('__Paranoidal-Nuclear__.controls.helion-magnets')
local F={name='pnuc-helion',period=5,settle=18,maximum=125,travel=300}
local dt,tau=F.period/60,2*math.pi
local abs,min,max,sin,cos=math.abs,math.min,math.max,math.sin,math.cos
local function unit(x) return min(1,max(0,x)) end
local function smooth(x) x=unit(x);return x*x*(3-2*x) end
local function track(a,b,k) return a+(b-a)*min(1,dt*k) end
local function peak(x) return 1/(1+x*x) end
-- These are the only fields that cross the blueprint/recipe-memory boundary.
F.pages={{'field','pitch','current','spin','bias'}, {'density','feed','preheat','rf'},
         {'radius','lift','elong','delta'}, {'freq','amp','phase','take','cool'}}
F.keys={};F.index={}
for _,page in ipairs(F.pages) do for _,k in ipairs(page) do F.keys[#F.keys+1]=k;F.index[k]=true end end
-- Cold-start settings only. Higher extraction is a player choice, not a cap.
local initial={68,46,49,39,50, 55,55,72,37, 49,49,46,39, 38,6,22,15,68}
function F.preset()
  local p={};for i,k in ipairs(F.keys) do p[k]=initial[i] end;return p
end
function F.clean(p)
  if type(p)~='table' then return end
  local out={}
  for _,k in ipairs(F.keys) do
    local v=p[k];if type(v)~='number' or v%1~=0 or v<0 or v>F.maximum then return end
    out[k]=v
  end
  return out
end
-- Settings are integer targets (including in memory and blueprints). Keep
-- fractional actuator positions only on the host. Changing one knob must not
-- restart the other seventeen, even during a stream of circuit updates.
function F.retune(s,old,target)
  for _,k in ipairs(F.keys) do
    if old[k]~=target[k] then
      s.actual=s.actual or F.clean(old)
      s.travel=s.travel or {}
      s.travel[k]={from=s.actual[k],elapsed=0}
    end
  end
end
function F.advance_controls(s,target)
  if not s.travel or s.breach then return end
  for k,motion in pairs(s.travel) do
    motion.elapsed=motion.elapsed+F.period
    if motion.elapsed>=F.travel then
      s.actual[k]=target[k];s.travel[k]=nil
    else
      -- Ease out from the current position. A nonzero initial slope keeps a
      -- slider moving even if the player sends a new target every step.
      local left=1-motion.elapsed/F.travel
      s.actual[k]=target[k]+(motion.from-target[k])*left*left
    end
  end
  if not next(s.travel) then s.travel=nil;s.actual=nil end
end
function F.new()
  local s={on=false,stage='off',age=0,field=0,current=0,spin=0,mass=0,temp=0,ion=0,
    angle=0,flow=0,cycle=0,lock=0,match=0,beat=0,phaseError=0,alpha=0,pressure=0,
    margin=1,bus=0,wall=0,strain=0,drift=0,contact=0,scar=0,arc=0,
    duty=0,gain=0,cost=0,surge=0,coast=F.settle,serial=0}
  M.update(s);return s
end
local function cue(s,name)
  s.cue=name;s.serial=s.serial+1
end
function F.start(s)
  if s.on or s.trip then return false end
  -- Restarting before rundown must not clear residual stress or liner heat.
  s.on=true;s.age=0;s.stage='charge';s.coast=0;s.warning=nil;s.waiting=nil
  cue(s,'lock');return true
end
local function clear_delay(s)
  s.rupture=nil;s.hazard=nil;s.clearTicks=nil
end
function F.stop(s,trip)
  if not s.on or s.breach then return end
  clear_delay(s)
  s.on=false;s.trip=trip;s.stage=trip or 'coast';s.warning=nil;s.coast=0
  s.duty=0;s.gain=0;s.cost=0;s.lit=false;s.surge=0
  -- A trip may leave a real impact fading out, but never invents a bolt.
  cue(s,trip and 'quench' or 'release')
end
local wall_limit,ion_limit=.38,.06
local wall_rate,ion_rate=.069,.53
function F.can_reset(s) return s.trip~=nil and s.wall<wall_limit and s.ion<ion_limit end
function F.reset_delay(s)
  if not s.trip or F.can_reset(s) then return 0 end
  -- Both limits are strict; at equality one more simulation step is needed.
  return math.floor(max((s.wall-wall_limit)/wall_rate,(s.ion-ion_limit)/ion_rate))+1
end
function F.reset(s)
  if F.can_reset(s) then
    s.trip=nil;s.stage='off';s.strain=0;cue(s,'lock');return true
  end
  return false
end
local function cooldown(s,block)
  s.coast=s.coast+dt;s.duty=0;s.gain=0;s.cost=0;s.lit=false;s.warning=nil
  s.bus=0;s.alpha=0;s.pressure=0;s.surge=0;s.margin=1;s.strain=max(0,s.strain-dt)
  s.wall=max(0,s.wall-dt*wall_rate);s.field=max(0,s.field-dt*.36);s.current=max(0,s.current-dt*.46)
  s.mass=max(0,s.mass-dt*.25);s.temp=max(0,s.temp-dt*.37);s.ion=max(0,s.ion-dt*ion_rate)
  s.lock=track(s.lock,0,4);s.match=0;s.phaseError=0;s.beat=0
  s.spin=max(0,s.spin-dt*.28);s.drift=track(s.drift,0,2)
  s.stage=s.trip or block or (s.field+s.temp+s.ion>0 and 'coast' or 'off')
end
local alerts={rupture='gap',overload='bus',wall='warm'}
local stages={rupture='rupturing',overload='overloading',wall='overheating'}
-- Keep the existing transient filter. Once protection arms, all three hazards
-- share a deadline: moving from one overload to another cannot buy more time.
local function protection(s,p,over,gap,contact)
  if M.latch(s) then return true end
  -- Keep the initiating fault on the panel while it still applies. If it
  -- clears, switch to the next unsafe reading without resetting the clock.
  local cause
  local lost=gap>0 or contact>.12
  if s.hazard=='rupture' and lost then cause='rupture'
  elseif s.hazard=='overload' and over>0 then cause='overload'
  elseif s.wall>=1 then cause='wall'
  elseif over>0 and over>=gap then cause='overload'
  elseif lost then cause='rupture' end
  if s.rupture then
    s.rupture=s.rupture-F.period
    if cause then
      s.hazard=cause;s.clearTicks=nil
    else
      -- Filter momentary crossings of the limit without tripping a reactor
      -- that is already back inside all three limits at the deadline.
      s.clearTicks=(s.clearTicks or 0)+F.period
      if s.clearTicks>=30 or s.rupture<=0 then clear_delay(s);s.strain=0 end
    end
  elseif cause and (s.wall>=1 or s.strain>=1 or contact>.12) then
    s.rupture=M.rupture;s.hazard=cause
  end
  if cause and s.rupture and not s.pulseTicks and s.ion>=.12 then
    local strength=cause=='rupture' and max(contact,.6)
      or max(contact,unit(.28+2*max(over,s.wall-1)))
    if M.touch(s,p,strength) then cue(s,'arc') end
    -- Even on the deadline, a third failed neighbour overrides the trip.
    if s.breach then return true end
  end
  if s.rupture and s.rupture<=0 then F.stop(s,s.hazard);return true end
  return false
end
function F.step(s,p,block)
  s.flow=s.flow+dt*(.24+3.1*s.spin);s.angle=s.flow%tau
  if not s.magnets then M.update(s) end
  if s.breach then
    -- Once a gap spans three shoes, the plasma is no longer controllable.
    -- Wall, fuel and remote inputs cannot cancel or extend evacuation.
    s.breach=max(0,s.breach-F.period);s.arc=1;s.scar=1
    s.cycle=(s.cycle+dt*14)%tau;s.ion=min(1,s.ion+dt);s.surge=min(1,s.surge+dt)
    return
  end
  M.fade(s,F.period)
  if not s.on or block then
    clear_delay(s)
    if s.on then
      if not s.waiting and s.age>1 then cue(s,'release') end
      s.age=0;s.waiting=true
    end
    cooldown(s,block);return
  end
  if s.waiting then s.waiting=nil;cue(s,'lock') end
  s.age=s.age+dt;s.coast=0
  local age=s.age
  -- 100 remains nominal. Values above it drive the same physical equations;
  -- keep limits on efficiencies, protection and native burner duty, not inputs.
  local field,pitch,current,spin,bias=p.field*.01,p.pitch*.01,p.current*.01,p.spin*.01,(p.bias-50)*.02
  local density,feed,preheat,rf=p.density*.01,p.feed*.01,p.preheat*.01,p.rf*.01
  local radius,lift,elong,delta=p.radius*.01,(p.lift-50)*.02,p.elong*.01,p.delta*.01
  local freq,amp,phase,take,cool=p.freq*.01,p.amp*.01,p.phase*.01,p.take*.01,p.cool*.01
  local ramp=smooth(age/2.1)
  s.field=track(s.field,field*ramp,2.4);s.current=track(s.current,current*ramp,1.9)
  s.spin=track(s.spin,spin*ramp,1.12)
  -- Density is a set point. Feed is valve conductance, not a second density
  -- slider: a narrow valve cannot keep pace with exhaust at high extraction.
  local charge=smooth((age-.9)/1.8)
  local capacity=feed*(1.51-.37*take-.18*s.alpha)
  local target=min(density,capacity)*charge
  s.mass=track(s.mass,target,.65+1.3*feed)
  local B,J,m,w=s.field,s.current,s.mass,s.spin
  local shape=1-.30*(elong-.57)^2-.22*(delta-.46)^2-.55*(radius-.52)^2
  local shear=pitch-.19-.57*J+.25*(B-.7)-.14*(elong-.5)
  local drift=bias+.57*lift+.25*(J-B)+.09*(w-.5)+.1*(delta-.5)
  s.drift=track(s.drift,drift,2.8)
  -- A moving natural mode. Frequency capture alone is insufficient: the
  -- phase must also feed the travelling wave rather than cancel it.
  local natural=.105+.36*w+.22*pitch+.17*s.alpha+.13*m-.11*(radius-.5)
  local phaseLag=.075+.23*J+.10*w+.12*lift+.11*(delta-.5)+.075*s.alpha
  s.beat=freq-natural;s.phaseError=(phase-phaseLag+.5)%1-.5
  local align=cos(tau*s.phaseError)
  s.match=peak(s.beat/(.043+.045*amp))*align
  s.lock=track(s.lock,s.match*amp,s.match*amp>s.lock and .73 or 1.28)
  s.cycle=(s.cycle+dt*tau*(.32+2.55*freq))%tau
  local pulse=amp*sin(s.cycle)
  local slip=amp*amp*(1-max(0,s.match))
  local geometry=shape-.78*abs(s.drift)-1.12*abs(shear)-.12*abs(w-.53)
  local fieldQuality=unit(.53+1.45*B-.50*J-.30*m)
  local conf=unit(geometry*fieldQuality+.2*s.lock-.22*slip-s.loss*.44)
  -- Coupled thermal branches. Preheat decouples as the gas ionises. Once the
  -- hot branch takes over, reaction heat can sustain a lower external drive.
  local seed=preheat*(1-.88*smooth((s.temp-.43)/.48))
  local hot=smooth((s.temp-.42)/.55)
  local burn=hot*unit(m*1.65)*conf
  s.alpha=track(s.alpha,burn,1.6)
  local drive=(.78*seed+.43*rf*(1+.46*s.lock)+.27*J*J)*charge
  local losses=.86+.28*take+.36*(m-.57)^2+.18*cool+.5*(1-conf)
  local equilibrium=(drive+1.20*s.alpha)*(.4+.60*conf)/losses
  s.temp=track(s.temp,equilibrium,.66+.36*rf)
  s.ion=track(s.ion,unit(m*1.67)*smooth((s.temp-.075)/.7),2.1)
  s.pressure=m*s.temp*(.87+.28*radius+.19*elong)
  local allowance=.34+1.36*B*B+.27*J+.13*w+.16*s.lock
  local offset=.5*abs(s.drift)+.48*abs(shear)+.19*slip+.2*abs(radius-.52)
  -- A fast field collapse is more dangerous than a cold, weak-field start.
  local recoil=max(0,.52-B)*s.ion*1.9
  local faultSector=s.weak[1+math.floor(s.angle*16/tau+.5)%16]
  s.margin=min(1,(allowance-.67*s.pressure-offset-.04*abs(pulse)-recoil)/.83-s.loss-.09*faultSector)
  s.bus=(.53*field^2+.24*pitch^2+.32*current^2+.22*spin^2+.33*rf^2+.27*seed^2
    +.15*cool^2+.19*amp^2+.10*take^2+.10*feed^2+.09*abs(bias))*ramp
  local contact=unit((.14-s.margin)*3.2)*s.ion
  -- A coherent wave can drive the exhaust past the steady-state wall load.
  -- There is no timer: the length of a burst depends on the heat already stored.
  local load=s.alpha*conf*take*(.5+.62*J)*(1+.64*max(0,s.lock))*(.72+.59*m)
  s.surge=track(s.surge,smooth((load-.91)/.54),1.85)
  local heating=.038*s.pressure+.026*s.bus+.10*max(0,s.temp-1.10)+.09*slip+.24*contact+.175*s.surge
  local sink=.006+.125*cool
  s.wall=max(0,s.wall+dt*(heating-sink*(.38+s.wall)))
  local over=max(0,s.bus-1);local gap=max(0,.08-s.margin)*charge
  local fault=max(over,gap)
  s.strain=unit(s.strain+dt*(fault>0 and (.19+1.35*fault) or -.42))
  if protection(s,p,over,gap,contact) then return end
  -- Continue computing actual load, temperature and yield throughout the delay.
  s.warning=nil
  if s.margin<.18 and charge>.7 then s.warning='gap'
  elseif s.bus>.96 then s.warning='bus'
  elseif s.wall>.73 then s.warning='warm'
  elseif slip>.32 then s.warning='slip'
  elseif m+.07<density and charge==1 and age>6 then s.warning='starved' end
  local lit=age>=3 and s.temp>.55 and s.ion>.28 and B>.24 and J>.12 and m>.13 and conf>.35
  if not s.lit and lit and not s.rupture then cue(s,'ignite') end
  s.lit=lit
  if s.rupture then
    local hazard=s.hazard or 'rupture'
    s.stage=stages[hazard];s.warning=alerts[hazard]
  elseif age<1 then s.stage='charge'
  elseif (feed==0 or density==0) and m<=.13 then s.stage='cold'
  elseif age<3 then s.stage='thread'
  elseif not lit then s.stage=age>9 and 'cold' or 'heating'
  elseif s.surge>.48 then s.stage='surge'
  elseif s.lock>.38 and s.alpha>.76 then s.stage='resonance'
  elseif s.alpha>.72 and drive<.32 then s.stage='sustain'
  elseif s.alpha>.68 then s.stage='burn'
  else s.stage='heating' end
  -- Net recovery coefficient of a *paid* deuterium joule. Overheads come
  -- out of fusion yield; there is no second electrical output or free source.
  local throughput=take*(.50+1.06*m)*(.52+.70*s.alpha)*(.77+.47*J)
  local draw=lit and unit(throughput*(1+.21*pulse)*unit(.73+1.65*s.margin)) or 0
  -- The field and injectors still consume cells during ignition and at closed
  -- extraction. Their native waste heat earns no fusion multiplier.
  local service=.006+.036*unit(s.bus)+.024*charge*(rf+seed)+.015*s.ion
  s.duty=service+(1-service)*draw
  local gross=(.34+2.36*s.alpha)*conf*(.78+.22*unit(s.temp))*(1+.45*s.lock)
  local cost=.19+.62*s.bus+.45*take^2+.36*slip+.30*abs(m-.61)
  s.cost=min(gross,cost)
  local recovery=min(2.85,max(0,gross-cost))*(1+.052*pulse)+1.16*s.surge
  s.gain=recovery*draw/s.duty
end
return F
