-- Physical health belongs to the host, never to the lifetime of a rented plot.
-- Physical slots stay east-first so existing damage, targets and arcs never
-- rotate. Public numbers start at north (physical slot 13), then clockwise.
local M={hp=10000,rupture=600,evacuation=300,pulse=30}
local min,max,floor=math.min,math.max,math.floor
local turn=2*math.pi
local function wrap(i) return (i-1)%16+1 end
function M.angle(i) return (i-1)*turn/16 end
function M.number(i) return wrap(i+4) end
function M.label(i) return string.format('%02d',M.number(i)) end
function M.update(s)
  local hp=s.magnets
  if not hp then
    hp={};s.magnets=hp
    for i=1,16 do hp[i]=M.hp end
  end
  s.weak=s.weak or {};s.failed=0;s.weakest=1;s.loss=0;s.triple=nil
  for i=1,16 do
    local gone=hp[i]<=0
    local left,right=hp[wrap(i-1)]<=0,hp[wrap(i+1)]<=0
    if gone then
      s.failed=s.failed+1
      if left and right and not s.triple then s.triple=i end
    end
    local d=(gone and 1 or .18*(1-hp[i]/M.hp)^2)+(left and .38 or 0)+(right and .38 or 0)
    s.weak[i]=d
    if d>s.loss then s.loss=d;s.weakest=i end
  end
  s.loss=s.loss*.066+min(s.failed,6)*.014
end
-- Native repair targets retain a fraction of a hit point at logical zero:
-- the failed winding remains selectable even at the bottom of its health bar.
local function sync(s,i)
  local o=s.targets and s.targets[i]
  if not (o and o.valid) then return end
  local hp=s.magnets[i]
  o.health=max(.125,hp)
  s.fields[i]=o.set_tooltip_field{id=s.fields[i],name={'pnuc-helion.magnet-id',M.label(i)},
    value=hp==0 and {'pnuc-helion.broken'} or {'pnuc-helion.hp',math.ceil(hp),M.hp}}
end
function M.refresh_labels(s)
  if s.targets and not s.northFirst then
    for i=1,16 do sync(s,i) end
    s.northFirst=true
  end
end
function M.bind(s,targets)
  if not s.magnets then M.update(s) end
  s.targets=targets;s.fields={};s.northFirst=nil
  M.refresh_labels(s)
end
-- Read only real increases: the native tool or repair cloud pays for them.
-- At logical zero the survival stub alone must never revive the winding.
local function receive(s,i,e)
  local hp=s.magnets[i]
  if not e or not e.valid then return false end
  local restored=e.health-max(.125,hp)
  if restored<=0 then return false end
  if not s.breach then s.magnets[i]=e.health>=M.hp and M.hp or hp+restored end
  sync(s,i)
  return not s.breach
end
function M.repaired(s,i,e)
  if s.targets and s.targets[i]==e and receive(s,i,e) then M.update(s) end
end
-- Robot and Nanobots repairs do not emit on_player_repaired_entity. Settle
-- before the next impact, even on a stopped reactor or after the last exit.
function M.collect(s)
  if not s.targets or s.loss==0 then return end
  local changed=false
  for i,hp in ipairs(s.magnets) do
    if hp<M.hp and receive(s,i,s.targets[i]) then changed=true end
  end
  if changed then M.update(s) end
end
local function hit(s,i,damage)
  i=wrap(i);s.magnets[i]=max(0,s.magnets[i]-floor(damage+.5));sync(s,i)
end
local function aim(s,p)
  -- A bus or wall discharge follows the rotating crest. When clearance is
  -- lost, the displaced orbit and gaps in the field also attract the arc.
  local best,score=nil,-math.huge
  for i=1,16 do
    local a=M.angle(i)
    local q=math.cos(a-s.angle)
    if s.margin<.14 then
      q=q+.72*s.drift*math.cos(a)-(p.lift-50)*.012*math.sin(a)+.6*s.weak[i]
    end
    if s.magnets[i]>0 and q>score then best,score=i,q end
  end
  return best
end
function M.latch(s,impact)
  if s.breach or not s.triple or not s.on or s.ion<.12 then return false end
  s.breach=M.evacuation;s.rupture=nil;s.hazard=nil;s.clearTicks=nil;s.pulseTicks=nil
  s.stage='breach';s.warning=nil;s.trip=nil
  -- The last hit can be at either end of the failed run. Do not shift it
  -- onto the middle shoe unless this gap already existed at ignition.
  s.strike=impact or s.triple;s.contact=M.angle(s.strike);s.scar=1;s.arc=1
  return true
end
-- A pulse owns one physical strike for its whole animation. Advancing it
-- never depends on a player, camera or render frame being present.
function M.fade(s,ticks)
  local left=max(0,(s.pulseTicks or 0)-ticks)
  s.pulseTicks=left>0 and left or nil
  s.scar=left/M.pulse;s.arc=max(0,1.5*s.scar-.5)
  if not s.pulseTicks then s.strike=nil end
end
function M.touch(s,p,amount)
  local i=aim(s,p)
  if not i then return false end
  -- Integrate the exposure into discrete blows rather than silently dealing
  -- damage on every physics step underneath one stationary bolt.
  local damage=(960+2640*amount)*(1+s.loss)*M.pulse/60
  hit(s,i,damage);hit(s,i-1,damage*.32);hit(s,i+1,damage*.32)
  M.update(s)
  s.strike=i;s.contact=M.angle(i);s.pulseTicks=M.pulse;s.scar=1;s.arc=1
  M.latch(s,i)
  return true
end
return M
