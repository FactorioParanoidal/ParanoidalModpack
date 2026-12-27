-- The twenty-fifth hour. No real locomotives on hidden rails: each train
-- is one swept interval, three cars and six windows on the same clock.
local A=require("legendary.afterglow")
local M={name="terminus",tier="citadel",size=64,relic="pd-relic-nightshift"}
local function platform(i) return 20-13*i end
function M.layout(plan,s)
  A.floor(plan,"stone-path")
  local d=s.data; d.tracks,d.tickets,d.count,d.misses={},{},0,0
  local side=plan.rng.chance(0.5) and 1 or -1
  for i=1,3 do
    local y=platform(i)+6
    plan:fill("lab-dark-1",-30,y-2,29,y+2)
    plan:fill("hazard-concrete-left",-30,y-3,29,y-3)
    plan:fill("hazard-concrete-right",-30,y+3,29,y+3)
    d.tracks[i]={y=y+0.5,sign=side,speed=0.16+i*0.04,at=-35-plan.rng.next(0,40)}
    d.tickets[i]={x=side*plan.rng.next(11,20),y=platform(i)+0.5}
    side=-side
  end
end
local function roll(row)
  local x,y,sign=row.at,row.y,row.sign
  for i,car in ipairs(row.cars) do
    local u=x-(i-1)*6
    -- The consist enters through a tunnel, not across the wall and the
    -- blank margin outside the map. Its simulation still uses the full tail.
    car.body.visible=u>-31 and u-5.8<31
    if car.body.visible then
      car.body.from,car.body.to={sign*math.max(-31,u-5.8),y},{sign*math.min(31,u),y}
    end
    car.a.visible,car.b.visible=math.abs(u-1.6)<30.5,math.abs(u-4.1)<30.5
    if car.a.visible then car.a.target={sign*(u-1.6),y} end
    if car.b.visible then car.b.target={sign*(u-4.1),y} end
  end
  row.head.visible=math.abs(x)<31
  if row.head.visible then row.head.target={sign*x,y} end
  row.signal.color=x>=-48 and x<=48 and A.rose or A.mint
end
function M.built(s)
  local d=s.data
  for i,r in ipairs(d.tracks) do
    for _,side in ipairs({-1,1}) do A.line(s,-31,r.y+side,31,r.y+side,A.fog,5) end
    A.line(s,-31,r.y,31,r.y,A.fog,40,0.5)
    r.signal=A.label(s,-26*r.sign,r.y-3.6,r.sign==1 and ">>>" or "<<<",A.rose,1.8)
    r.cars={}
    for j=1,3 do
      r.cars[j]={body=A.line(s,0,0,1,1,A.violet,90),a=A.disc(s,0,0,0.6,A.gold),b=A.disc(s,0,0,0.6,A.gold)}
    end
    r.head=A.disc(s,0,0,1.55,A.rose); roll(r)
    local t=d.tickets[i]
    t.ring=A.disc(s,t.x,t.y,2.4,A.gold,true)
    t.tag=A.label(s,t.x,t.y,tostring(i)..":00",A.ink)
  end
  A.label(s,0,25,"25:00",A.gold,3)
  A.label(s,0,-26,A.msg("terminus-gate"),A.white)
  A.disc(s,0,-23,2.5,A.mint,true)
end
function M.tick(s,ctx,K)
  local d=s.data
  for _,r in ipairs(d.tracks) do
    r.previous=r.at
    r.at=r.at+6*r.speed
    if r.at>51 then r.at,r.previous=-55,-55 end
    roll(r)
  end
  for _,p in ipairs(ctx.players) do
    if p.inside and not p.vehicle then
      local hit=false
      for _,r in ipairs(d.tracks) do
        local x=p.rx*r.sign
        if math.abs(p.ry-r.y)<1.9 and x>=r.previous-18 and x<=r.at+1.5 then
          hit=true
          local at=ctx.surface.find_non_colliding_position(p.char.name,{0,24},3,0.5)
          if at and p.char.teleport(at) then
            if d.misses then d.misses=d.misses+1 end
            K.float(s,at,A.msg("terminus-miss"),A.rose)
            K.damage(p.char,45,"physical")
          end
          break
        end
      end
      if not hit then
        for i,t in ipairs(d.tickets) do
          if not t.taken and K.dist(p.pos,t)<=2.4 then
            t.taken=true; t.ring.color=A.mint; t.tag.text="+"; d.count=d.count+1
            A.burst(s,t.x,t.y,4,A.gold)
            A.cue(p.player,"punch")
          end
        end
        if d.count==3 and K.dist(p.pos,{x=0,y=-23})<=2.5 then return A.finish(s,p.player) end
      end
    end
  end
end
function M.hud(s,p,flow,K)
  K.station(flow,s.data.count<3 and A.msg("terminus-hud",s.data.count) or A.msg("terminus-gate"))
end
function M.solved(s)
  for i=-2,2 do
    local x=i*10
    A.box(s,x,0,9.7,6,A.ink)
    for j=-1,1 do A.box(s,x+j*2.7,-0.5,1.8,2.6,A.gold) end
    for _,dx in ipairs({-2.8,2.8}) do A.disc(s,x+dx,3.3,1,A.ice,true) end
  end
  A.label(s,0,-7,"25:01",A.gold,3); A.signature(s)
end
return M
