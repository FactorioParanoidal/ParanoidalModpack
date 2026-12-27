-- The paper sanctuary. No unit AI or hidden blockers: seven little kites
-- flee nearby boots. Their two strokes also show their actual heading.
local A=require("legendary.afterglow")
local M={name="flock",tier="trial",size=64,relic="pd-relic-roost"}
local function gull(s,x,y,c)
  return {A.line(s,x-1,y,x,y-1,c,8),A.line(s,x,y-1,x+1,y,c,8)}
end
function M.layout(plan,s)
  A.floor(plan,"grass-1")
  plan:disc("grass-2",0,0,24)
  plan:fill("stone-path",-7,-28,6,-23)
  local d=s.data; d.birds,d.home={},0
  for i=1,7 do d.birds[i]={x=(i-4)*5,y=plan.rng.next(-6,13),vx=0,vy=-1} end
  for i=0,3 do
    plan:put("tree-01",-12-i*5,-26,{invincible=true,locked=true})
    plan:put("tree-01",12+i*5,-26,{invincible=true,locked=true})
  end
end
local function pose(b,t)
  local l,r=b.wing[1],b.wing[2]
  local mid={b.x+b.vx*0.6,b.y+b.vy*0.6}; local f=0.85+0.32*math.sin(t)
  l.from,l.to={b.x-b.vy*f,b.y+b.vx*f},mid
  r.from,r.to=mid,{b.x+b.vy*f,b.y-b.vx*f}
end
function M.built(s)
  local d=s.data
  for i,b in ipairs(d.birds) do b.wing=gull(s,b.x,b.y,A.white); pose(b,i) end
  A.path(s,{-7,-25,-7,-22,7,-22,7,-25},A.gold,8)
  A.label(s,0,-25,A.msg("flock-nest"),A.gold)
  A.box(s,0,0,42,44,A.white,true)
end
-- A single shared observation circle follows a chosen bird. It always
-- reports the same closest pedestrian the escape calculation actually used.
local SCARE = 7
function M.sleep(s)
  local d=s.data
  d.watch,d.runner=nil,nil
  if d.range and d.range.valid then d.range.visible=false end
end
function M.action(s,p,action,K)
  local d=s.data
  if not s.parent or not (s.state=="dormant" or s.training) or p.physical_surface_index~=s.surface then return end
  if d.watch then
    if action=="unwatch-"..d.watch then M.sleep(s) end
    return
  end
  if action~="watch" then return end
  local x,y=K.rel(s,p.physical_position)
  local nearest,dist
  for i,b in ipairs(d.birds) do
    if not b.safe then
      local r=(x-b.x)^2+(y-b.y)^2
      if not dist or r<dist then nearest,dist=i,r end
    end
  end
  if not nearest then return end
  d.watch=nearest
  local bird=d.birds[nearest]
  local at=K.abs(s,bird.x,bird.y)
  if d.range and d.range.valid then
    d.range.target,d.range.color,d.range.visible=at,A.ice,true
  else d.range=K.circle(s,at,SCARE,A.ice,nil,false,true) end
end
function M.hud(s,p,flow,K)
  local d=s.data
  local tip=A.msg("flock-tip",SCARE)
  if d.watch then
    local state=d.runner and A.msg("flock-flee",d.watch,d.runner) or A.msg("flock-still",d.watch)
    tip={"",state,"\n",tip}
  end
  K.station(flow,A.msg("flock-hud",d.home),d.watch and "unwatch-"..d.watch or "watch",
    d.watch and A.msg("flock-hide",d.watch) or A.msg("flock-watch"),tip)
end
local function clamp(n) return math.max(-21,math.min(21,n)) end
local function snapshot(birds)
  local flock={}
  for i,b in ipairs(birds) do
    if not b.safe then
      local k=4*i-3
      flock[k],flock[k+1],flock[k+2],flock[k+3]=b.x,b.y,b.vx,b.vy
    end
  end
  return flock
end
local function steer(flock,count,i,b,p,len)
  if len==0 then return 0,b.y>=21 and -1 or 1 end
  local vx,vy=(b.x-p.rx)/len,(b.y-p.ry)/len
  local sx,sy,weight=0,0,0
  for j=1,count do
    local k=4*j-3
    local x=flock[k]
    if j~=i and x~=nil then
      local dx,dy=x-b.x,flock[k+1]-b.y
      local q=(dx*dx+dy*dy)/36
      if q<1 then
        local w=1-q
        -- Repel inside three tiles, gently pull farther out, and align.
        local pull=(q-0.25)/6
        sx=sx+w*(dx*pull+0.25*flock[k+2])
        sy=sy+w*(dy*pull+0.25*flock[k+3])
        weight=weight+w
      end
    end
  end
  if weight==0 then return vx,vy end
  -- Bias the escape without creating or reversing either component.
  local gain=0.2/math.max(1,weight)
  vx=vx+gain*math.abs(vx)*sx
  vy=vy+gain*math.abs(vy)*sy
  local speed=math.sqrt(vx*vx+vy*vy)
  return vx/speed,vy/speed
end
function M.tick(s,ctx)
  local d=s.data
  local flock
  for i,b in ipairs(d.birds) do
    if not b.safe then
      local near,dist=nil,SCARE*SCARE
      for _,p in ipairs(ctx.players) do
        local rr=(p.rx-b.x)^2+(p.ry-b.y)^2
        if p.inside and not p.vehicle and rr<dist then near,dist=p,rr end
      end
      if near then
        flock=flock or snapshot(d.birds)
        local len=math.sqrt(dist)
        local vx,vy=steer(flock,#d.birds,i,b,near,len)
        local pace=0.24+(SCARE-len)*0.064
        -- A clear service lane behind every boundary lets the herder get
        -- behind a cornered bird. The north fence catches everyone else.
        local x=clamp(b.x+pace*vx)
        local y=math.min(21,math.max(-22,b.y+pace*vy))
        local dx,dy=x-b.x,y-b.y
        if dx~=0 or dy~=0 then
          local moved=math.sqrt(dx*dx+dy*dy)
          b.vx,b.vy=dx/moved,dy/moved
        end
        b.x,b.y=x,y
        if b.y<=-22 and math.abs(b.x)<=7 then
          b.safe=true; d.home=d.home+1
          A.burst(s,b.x,b.y,3,A.mint)
          b.x,b.y,b.vx,b.vy=(i-4)*3,-28,0,-1
          for _,wing in ipairs(b.wing) do wing.color=A.gold end
          if d.home==7 then return A.finish(s,near.player) end
        end
        pose(b,ctx.tick*(0.092+0.002*i)+i)
      end
      if d.watch==i then
        if b.safe or not d.range.valid then M.sleep(s)
        elseif near then
          d.range.target={b.x,b.y}
          if not d.runner then d.range.color=A.gold end
          local p=near.player
          d.runner=p.name~="" and p.name or "#"..p.index
        elseif d.runner then d.runner,d.range.color=nil,A.ice end
      end
    end
  end
end
function M.solved(s)
  A.disc(s,0,-8,11,A.gold)
  for i=-3,3 do gull(s,i*6,-10+math.abs(i)*6,math.abs(i)<2 and A.ink or A.white) end
  A.signature(s)
end
return M
