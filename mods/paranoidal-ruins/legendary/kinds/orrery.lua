-- Three different orbital periods. A clutch stops its moon exactly where
-- it is, including a miss. The alignment test reads the displayed azimuth.
local A = require("legendary.afterglow")
local M = {name="orrery",tier="trial",size=64,relic="pd-relic-daybreak"}
-- Even the innermost moon stays in the capture sector for over three
-- seconds: the player still needs time to mine the lever after seeing '!'.
local turn, aperture = 2*math.pi, 0.56
local radii, periods, metal = {7,13,19}, {1080,-1320,1620}, {A.gold,A.ice,A.violet}
local function xy(angle,r) return math.sin(angle)*r,-4-math.cos(angle)*r end
local function north(angle) return math.cos(angle)>=math.cos(aperture) end

function M.layout(plan,s)
  A.floor(plan)
  for i=1,3 do
    plan:disc("lab-dark-2",0,-4,radii[4-i]+1)
    plan:disc("lab-dark-1",0,-4,radii[4-i]-1)
    plan:lever(tostring(i),(i-2)*5,19)
  end
  s.data.angle,s.data.held,s.data.misses={},{},0
  for i=1,3 do s.data.angle[i]=plan.rng.next(2,10)*turn/12 end
end

local function dial(s,i)
  local d=s.data
  local x,y=xy(d.angle[i],radii[i])
  local arm,moon,tag=d.arm[i],d.moon[i],d.tag[i]
  arm.to,moon.target={x,y},{x,y}
  local aligned=north(d.angle[i])
  local state=d.held[i] and (aligned and "  +" or "  X") or (aligned and "  !" or "  ...")
  if d.status[i]==state then return end
  d.status[i]=state
  moon.color=aligned and A.mint or metal[i]
  tag.text=tostring(i)..state
  tag.color=d.held[i] and (aligned and A.mint or A.rose) or metal[i]
end

function M.built(s)
  local d=s.data
  d.arm,d.moon,d.tag,d.status={},{},{},{}
  for _,side in ipairs({-1,1}) do
    local x,y=xy(aperture*side,22)
    A.line(s,0,-4,x,y,A.mint,5,0.65)
  end
  A.disc(s,0,-4,4,A.gold); A.disc(s,0,-4,3.3,A.white)
  for i=1,3 do
    A.disc(s,0,-4,radii[i],metal[i],true)
    d.arm[i]=A.line(s,0,-4,0,1,metal[i],3)
    d.moon[i]=A.disc(s,0,1,1.52,metal[i])
    d.tag[i]=A.label(s,(i-2)*5+0.5,17,"",metal[i],1.6)
    dial(s,i)
  end
  A.label(s,0,-27,A.msg("orrery-north"),A.mint)
end
function M.tick(s,ctx)
  local d=s.data
  for i=1,3 do
    if not d.held[i] then d.angle[i]=(d.angle[i]+turn*6/periods[i])%turn; dial(s,i) end
  end
end
function M.lever(s,key,p,e)
  local d,i=s.data,tonumber(key)
  d.held[i]=not d.held[i]; dial(s,i)
  if d.held[i] and not north(d.angle[i]) and d.misses then d.misses=d.misses+1 end
  for j=1,3 do if not (d.held[j] and north(d.angle[j])) then return A.retry(s,key,e) end end
  A.finish(s,p)
end
function M.hud(s,p,flow,K) K.station(flow,A.msg("orrery-hud")) end
function M.solved(s)
  -- Totality: stop the clock, erase all tracks, leave only the corona.
  for i=1,60 do
    local a=i*turn/60
    local r=11+4*math.cos(5*a)^2+(i%3)*1.8
    A.line(s,8*math.cos(a),8*math.sin(a),r*math.cos(a),r*math.sin(a),i%3==0 and A.white or A.gold,i%3+3)
  end
  A.disc(s,0,0,9,A.gold); A.disc(s,0,0,8.4,A.ink); A.star(s,-6,6,3,A.white)
  A.signature(s)
end
return M
