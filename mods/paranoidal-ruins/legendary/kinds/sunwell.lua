-- A portable sunrise. The collector shadows one player along the south
-- rail. Catch off-centre to steer; a miss costs heat, never another relic.
local A=require("legendary.afterglow")
local M={name="sunwell",tier="citadel",size=64,relic="pd-relic-crucible"}
local function clamp(x) return math.max(-20,math.min(20,x)) end
function M.layout(plan,s)
  A.floor(plan)
  plan:fill("lab-dark-2",-24,-21,23,17)
  plan:fill("hazard-concrete-left",-25,18,24,18)
  plan:fill("refined-concrete",-25,19,24,24)
  s.data.lenses,s.data.count,s.data.misses={},0,0
  for i=1,5 do s.data.lenses[i]={x=(i-3)*9+plan.rng.next(-1,1),y=-16} end
end
function M.built(s)
  local d=s.data
  for i,t in ipairs(d.lenses) do
    A.disc(s,t.x,t.y,3.4,A.white,true)
    t.bulb=A.disc(s,t.x,t.y,2.8,A.ink)
    t.tag=A.label(s,t.x,t.y,tostring(i),A.white)
  end
  A.box(s,0,-1.5,48,39,A.ice,true)
  d.bar=A.line(s,-4,18,4,18,A.mint,24)
  d.ray=A.line(s,0,17,0,-16,A.gold,3,0.5)
  d.sun=A.disc(s,0,16,1.4,A.gold)
  d.halo=A.disc(s,0,16,2,A.rose,true)
  A.label(s,0,22,A.msg("sunwell-rail"),A.ink)
end
local function on_rail(p) return p.ry>=18 and p.ry<=26 and math.abs(p.rx)<=25 and not p.vehicle end
local function park(d,x)
  if d.charge then
    d.charge.tag.text=tostring(d.charge.number); d.charge.bulb.color=A.ink; d.charge=nil
  end
  d.owner,d.x,d.y=nil,x,16
  d.sun.target,d.halo.target={x,16},{x,16}
  d.ray.from,d.ray.to,d.ray.visible={x,16},{x,-16},true
end
function M.sleep(s) park(s.data,0) end
function M.action(s,p,action)
  local d,at=s.data,p.physical_position
  if action~="serve" or d.owner or not on_rail{rx=at.x,ry=at.y} then return end
  d.owner,d.x,d.y,d.vx,d.vy=p.index,clamp(at.x),16,0,-0.9
  d.ray.visible=false
end
function M.hud(s,p,flow,K)
  local d=s.data
  K.station(flow,A.msg("sunwell-hud",d.count,d.misses),not d.owner and "serve",A.msg("sunwell-serve"))
end
local function step_x(x,vx)
  x=x+vx
  if math.abs(x)>23 then return (x>0 and 23 or -23),-vx end
  return x,vx
end
local function shot(impact,paddle,vy)
  return (impact-paddle)*0.25,-math.min(1.6,vy+0.09)
end
local function preview(d,paddle)
  if d.vy<=0 or d.y<8 or (d.charge and d.count==4) then return false end
  local impact,y,vx=d.x,d.y,d.vx
  for _=1,11 do
    impact,vx=step_x(impact,vx)
    y=y+d.vy
    if y>=17 then
      if math.abs(impact-paddle)>4 then return false end
      local dx,dy=shot(impact,paddle,d.vy)
      -- The top-impact tick advances x before clamping y.
      local topSteps=math.ceil(33/(-dy))
      local endX,endY=math.max(-23,math.min(23,impact+topSteps*dx)),-16
      if dx~=0 then
        local wall=dx>0 and 23 or -23
        local wallSteps=math.max(1,math.ceil((wall-impact)/dx))
        if wallSteps<topSteps then endX,endY=wall,17+wallSteps*dy end
      end
      d.ray.from,d.ray.to={impact,17},{endX,endY}
      return true
    end
  end
  return false
end
function M.tick(s,ctx,K)
  local d=s.data; local keeper
  for _,p in ipairs(ctx.players) do
    if on_rail(p) and (not d.owner or d.owner==p.player.index) then keeper=p; break end
  end
  if not keeper then if d.owner then park(d,0) end; return end
  local x=clamp(keeper.rx)
  d.bar.from,d.bar.to={x-4,18},{x+4,18}
  if not d.owner then park(d,x); return end
  d.x,d.vx=step_x(d.x,d.vx)
  d.y=d.y+d.vy
  if d.y<=-16 then
    d.y=-16; d.vy=math.abs(d.vy)
    for i,t in ipairs(d.lenses) do
      if not t.lit and math.abs(d.x-t.x)<=3.4 then
        d.charge=t; t.number=i; t.tag.text="!"; t.bulb.color=A.rose
        break
      end
    end
  elseif d.y>=17 then
    if math.abs(d.x-x)>4 then
      d.misses=d.misses+1; A.burst(s,d.x,18,5,A.rose)
      park(d,x); K.damage(keeper.char,35,"fire"); return
    end
    if d.charge then
      local t=d.charge; d.charge=nil
      t.lit=true; t.tag.text="+"; t.tag.color=A.ink; t.bulb.color=A.gold
      d.count=d.count+1; A.burst(s,t.x,t.y,6,A.white)
      if d.count==5 then return A.finish(s,keeper.player,A.msg("sunwell-result",d.misses)) end
      A.cue(keeper.player,"lens")
    end
    d.vx,d.vy=shot(d.x,x,d.vy); d.y=17
  end
  local visible=preview(d,x)
  if d.ray.visible~=visible then d.ray.visible=visible end
  d.sun.target,d.halo.target={d.x,d.y},{d.x,d.y}
  d.halo.radius=2+0.25*math.sin(ctx.tick/8)
end
function M.solved(s)
  A.disc(s,0,1,13,A.rose); A.disc(s,0,1,12,A.gold); A.disc(s,0,1,10,A.white)
  for i=0,6 do A.line(s,-22,2+i*2,22,2+i*2,A.ink,10+i*5) end
  A.line(s,-22,1,22,1,A.gold,8); A.signature(s)
end
return M
