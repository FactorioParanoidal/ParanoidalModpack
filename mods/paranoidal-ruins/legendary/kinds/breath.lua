-- The workshop's last breath. The bellows beat on hall time. Each pulse can
-- light one alveolus; a missed beat loses the spark, not the lit tissue.
local A=require("legendary.afterglow")
local M={name="breath",tier="citadel",size=64,relic="pd-relic-northwind"}
local source,lip={x=0,y=-22},{x=0,y=23}
function M.layout(plan,s)
  A.floor(plan)
  local d=s.data
  d.cells,d.count,d.misses={},0,0
  local sign=plan.rng.chance(0.5) and 1 or -1
  for i=1,3 do
    local x,y=sign*plan.rng.next(7,12),(i-2)*12
    d.cells[i]={x=x,y=y}
    plan:disc("stone-path",x,y,4); sign=-sign
  end
  plan:fill("lab-dark-2",-2,-26,1,25)
end
function M.built(s)
  local d=s.data
  d.ribs={}
  for _,side in ipairs({-1,1}) do
    for i=-4,4 do
      local base=(i+4)*math.pi/8
      local y=i*4
      local width=10+12*math.sin(base)
      local x=side*width
      local bone=A.line(s,side*2,y+2,x,y-1,A.fog,10)
      local tip=A.disc(s,x,y-1,0.65,A.violet)
      d.ribs[#d.ribs+1]={line=bone,tip=tip,x=x,y=y-1}
    end
  end
  for i,c in ipairs(d.cells) do
    c.ring=A.disc(s,c.x,c.y,3.8,A.ice,true)
    c.tag=A.label(s,c.x,c.y-1.6,tostring(i),A.white)
  end
  A.disc(s,0,-22,3,A.gold,true); A.label(s,0,-26,A.msg("breath-core"),A.gold)
  A.disc(s,0,23,3,A.mint,true); A.label(s,0,27,A.msg("breath-door"),A.mint)
  d.spark=A.disc(s,0,-22,1.2,A.gold)
end
local function drop(d)
  d.carrier,d.beat=nil,nil; d.spark.target=source
end
function M.sleep(s) drop(s.data) end
function M.tick(s,ctx,K)
  local d=s.data
  local owner
  for _,p in ipairs(ctx.players) do
    if p.inside and not p.vehicle then
      if not d.carrier and K.dist(p.pos,source)<=3 then
        d.carrier=p.player.index; d.period=K.ticks(6); d.beat=ctx.tick+d.period
      end
      if p.player.index==d.carrier then owner=p end
    end
  end
  if not owner then if d.carrier then drop(d) end; return end
  d.spark.target={owner.rx,owner.ry-1.6}
  local left=d.beat-ctx.tick
  local scale=0.66+0.34*math.sin(math.pi*left/d.period)
  for _,rib in ipairs(d.ribs) do
    local v={rib.x*scale,rib.y}
    rib.line.to,rib.tip.target=v,v
    rib.tip.color=left<=120 and A.rose or A.violet
  end
  if d.count==3 and K.dist(owner.pos,lip)<=3 then return A.finish(s,owner.player) end
  if left>0 then return end
  d.beat=ctx.tick+d.period
  for _,c in ipairs(d.cells) do
    if K.dist(owner.pos,c)<=3.8 then
      if not c.lit then
        c.lit=true; d.count=d.count+1
        c.tag.text="+"; c.ring.color=A.mint; c.ring.filled=true
        A.burst(s,c.x,c.y,6,A.mint)
        A.cue(owner.player,"valve")
      end
      return
    end
  end
  drop(d)
  if d.misses then d.misses=d.misses+1 end
  K.say(s,A.msg("breath-lost")); K.effect(s,"explosion",owner.pos)
  K.damage(owner.char,65,"physical")
end
function M.hud(s,p,flow,K)
  local d=s.data
  if not d.carrier then K.station(flow,A.msg("breath-start",d.count)); return end
  local owner=game.get_player(d.carrier)
  K.station(flow,A.msg(d.count==3 and "breath-return" or "breath-hud",d.count,K.clock(d.beat-s.clock),owner and owner.name or "—"))
end
function M.solved(s)
  for _,side in ipairs({-1,1}) do
    for i=1,9 do
      local a=i*math.pi/10
      local x=side*(8+13*math.sin(a)); local y=18*math.cos(a)
      A.path(s,{0,20,side*4,y/2,x,y,side*6,y},i%2==0 and A.ice or A.mint,6)
      A.disc(s,x,y,1,A.gold)
    end
  end
  A.path(s,{-9,0,-5,0,-3,-5,1,5,4,-3,6,0,10,0},A.rose,10); A.signature(s)
end
return M
