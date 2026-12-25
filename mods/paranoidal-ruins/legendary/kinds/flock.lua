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
function M.hud(s,p,flow,K) K.station(flow,A.msg("flock-hud",s.data.home)) end
local function clamp(n) return math.max(-21,math.min(21,n)) end
function M.tick(s,ctx)
  local d=s.data
  for i,b in ipairs(d.birds) do
    if not b.safe then
      local near,dist=nil,49
      for _,p in ipairs(ctx.players) do
        local rr=(p.rx-b.x)^2+(p.ry-b.y)^2
        if p.inside and not p.vehicle and rr<dist then near,dist=p,rr end
      end
      if near then
        local len=math.sqrt(dist)
        if len>0.05 then b.vx,b.vy=(b.x-near.rx)/len,(b.y-near.ry)/len end
        local pace=0.24+(7-len)*0.064
        -- A clear service lane behind every boundary lets the herder get
        -- behind a cornered bird. The north fence catches everyone else.
        b.x=clamp(b.x+pace*b.vx)
        b.y=math.min(21,math.max(-22,b.y+pace*b.vy))
        if b.y<=-22 and math.abs(b.x)<=7 then
          b.safe=true; d.home=d.home+1
          A.burst(s,b.x,b.y,3,A.mint)
          b.x,b.y,b.vx,b.vy=(i-4)*3,-28,0,-1
          for _,wing in ipairs(b.wing) do wing.color=A.gold end
          if d.home==7 then return A.finish(s,near.player) end
        end
        pose(b,ctx.tick/10+i)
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
