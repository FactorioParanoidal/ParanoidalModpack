-- Decommission the demolition robot. Its enormous hands and eye
-- are projections around three real, sealed armour cores. All attacks are
-- announced. In Truce the same open locks can be released at arm's length.
local A=require("legendary.afterglow")
local C=require("legendary.config")
local M={name="titan",tier="citadel",size=64,relic="pd-relic-knuckle"}
local cores={{x=-14.5,y=0.5},{x=14.5,y=0.5},{x=0.5,y=-14.5}}
function M.layout(plan,s)
  A.floor(plan,"lab-dark-2")
  for i,t in ipairs(cores) do
    plan:disc("refined-concrete",t.x,t.y,5)
    plan:put("iron-chest",t.x-0.5,t.y-0.5,{key="core"..i,required=true,force="legend",
      locked=true,sealed=true,invincible=true})
  end
  plan:fill("hazard-concrete-left",-30,15,29,15)
  s.data.next=plan.rng.next(1,2)
end
local function skull(s,c)
  A.path(s,{-9,-11,-9,-20,-6,-23,6,-23,9,-20,9,-11,5,-6,-5,-6,-9,-11},c,12)
  for i=-2,2 do A.line(s,i*1.6,-10,i*1.6,-7,c,10) end
  A.disc(s,0.5,-14.5,4.2,c,true)
end
function M.built(s)
  local d=s.data
  skull(s,A.fog); d.locks={}
  for i,pos in ipairs(cores) do
    d.locks[i]=A.disc(s,pos.x,pos.y,2.4,A.ice,true)
    if i<3 then
      local k=i==1 and -1 or 1
      A.path(s,{k*9,-16,k*20,-19,k*25,-10,k*19,0},A.fog,55)
      for j=1,4 do
        A.box(s,k*(7+3*j),4+(j%3)*0.55,2.6,6,A.fog)
        A.box(s,k*(7+3*j),6+(j%3)*0.55,2.6,1,A.gold)
      end
    end
  end
  d.sight=A.disc(s,0,0,5,A.rose,true); d.sight.visible=false
  d.aim=A.line(s,0,0,1,1,A.rose,6,0.7); d.aim.visible=false
  d.beams={}
  for i=1,3 do
    local warning=A.line(s,0,0,1,1,A.rose,64,0.65)
    warning.visible=false; d.beams[i]={warning=warning}
  end
  A.label(s,0,18,A.msg("titan-line"),A.gold)
end
local function shield(s,K,open)
  local d=s.data
  for i=1,3 do
    local core=K.get(s,"core"..i)
    d.locks[i].visible=core~=nil
    if core then
      core.destructible=i==open
      d.locks[i].color=i==open and A.rose or A.ice
      d.locks[i].radius=i==open and 1.2 or 2.4
    end
  end
end
local function lower(d)
  d.sight.visible,d.aim.visible=false,false
  for _,beam in ipairs(d.beams) do beam.warning.visible=false end
end
function M.sleep(s,K)
  local d=s.data
  d.target,d.until_tick,d.part=nil,nil,nil
  lower(d)
  shield(s,K)
end

-- Once both palms are gone the eye fans out three cutting beams. Freeze
-- the aim at telegraph time and clip the displayed strike at the walls.
local function focus(d)
  local eye=cores[3]
  local x,y=d.target.x-eye.x,d.target.y-eye.y
  local len=math.sqrt(x*x+y*y)
  if len<0.01 then x,y=0,1 else x,y=x/len,y/len end
  for i,b in ipairs(d.beams) do
    local a=(i-2)*0.45
    b.dx,b.dy=x*math.cos(a)-y*math.sin(a),x*math.sin(a)+y*math.cos(a)
    local function limit(v,u)
      if math.abs(u)<0.001 then return math.huge end
      return ((u>0 and 31 or -31)-v)/u
    end
    b.length=math.min(limit(eye.x,b.dx),limit(eye.y,b.dy))
    b.tip={x=eye.x+b.dx*b.length,y=eye.y+b.dy*b.length}
    b.warning.from,b.warning.to,b.warning.visible=eye,b.tip,true
  end
end
local function cut(s,ctx,K)
  local eye=cores[3]
  for _,b in ipairs(s.data.beams) do K.line(s,eye,b.tip,A.gold,18,64) end
  for _,p in ipairs(ctx.players) do
    local x,y=p.rx-eye.x,p.ry-eye.y
    for _,b in ipairs(s.data.beams) do
      local t=x*b.dx+y*b.dy
      if p.inside and t>=0 and t<=b.length and math.abs(x*b.dy-y*b.dx)<=1 then
        K.damage(p.char,95,"laser"); break -- crossing the focus is still a single hit
      end
    end
  end
end
local function arm(s,K,tick,p)
  local d=s.data
  local i=d.next
  if not K.get(s,"core"..i) then i=3-i end
  if not K.get(s,"core"..i) then i=3 end
  -- One servo wind-up as the eye takes over, not on every volley.
  if i==3 and d.part~=3 then A.cue(p.player,"servo") end
  d.part,d.next=i,i==1 and 2 or 1
  d.target={x=p.rx,y=p.ry}; d.until_tick=tick+K.ticks(i==3 and 2 or 3)
  if i==3 then focus(d) else
    d.sight.target,d.sight.visible=d.target,true
    d.aim.from,d.aim.to,d.aim.visible=cores[i],d.target,true
  end
  shield(s,K)
end
function M.tick(s,ctx,K)
  local d=s.data
  if not K.get(s,"core3") then return A.finish(s) end
  if d.until_tick and ctx.tick<d.until_tick then return end
  if d.target then
    local at=d.target
    lower(d)
    d.target=nil; d.until_tick=ctx.tick+K.ticks(d.part==3 and 3 or 5)
    shield(s,K,d.part)
    local pos=cores[d.part]
    A.burst(s,pos.x,pos.y,5,A.rose)
    if d.part==3 then return cut(s,ctx,K) end
    K.line(s,pos,at,A.gold,18,42)
    K.explode(s,at,5,130)
    return
  end
  for _,p in ipairs(ctx.players) do
    if p.inside and p.ry<15 then arm(s,K,ctx.tick,p); return end
  end
  if d.part then M.sleep(s,K) end
end
local function latch(s,p,K)
  if not C.ferocity().truce or not s.data.part then return end
  local core=K.get(s,"core"..s.data.part)
  if core and core.destructible and K.dist(core.position,p.physical_position)<=4 then return core end
end
function M.action(s,p,action,K)
  if action~="unbolt" then return end
  local core=latch(s,p,K)
  if core then core.destroy() end
end
function M.hud(s,p,flow,K)
  local d=s.data
  if not d.part then K.station(flow,A.msg("titan-ready")); return end
  local part=A.msg(({"titan-left","titan-right","titan-eye"})[d.part])
  local key=d.target and "titan-warn" or C.ferocity().truce and "titan-open" or "titan-shoot"
  K.station(flow,A.msg(key,part,K.clock(d.until_tick-s.clock)),latch(s,p,K) and "unbolt",A.msg("titan-unbolt"))
end
local function shelter(s)
  -- Bent I-beams, a stem between two rivets and a hand held palm down.
  for _,k in ipairs({-1,1}) do
    A.path(s,{k*22,13,k*13,18,k*4,17,k*2,19},A.fog,25)
    A.path(s,{k*22,14,k*13,19,k*4,18,k*2,20},A.ice,4)
    A.disc(s,k*4,17,0.48,A.gold)
  end
  A.path(s,{0,18,0,14,-1,11,0,9},A.mint,10)
  A.path(s,{-0.4,14,-4,13,-6,10,-2,11,-0.4,14,2,10,5,9,4,12,-0.4,14},A.mint,9)
  A.path(s,{-22,-4,-16,3,-10,1,-6,-2,4,-2,7,0,8,4,4,6,-6,6,-11,9,-18,8,-23,1},A.ice,14)
  for i=0,3 do
    local x,y=5+i*0.6,-2+i*2.15
    A.path(s,{x,y,x+5,y,x+9,y+2,x+10,y+4},A.gold,18)
    A.disc(s,x+5,y,0.44,A.ink)
  end
  A.path(s,{-7,5,-4,8,-7,11,-10,10},A.gold,17)
  s.sheltered=true
end

function M.solved(s)
  skull(s,A.mint)
  A.path(s,{-3,-14,0,-12,4,-14},A.gold,10)
  shelter(s)
  A.signature(s)
end

-- Match the entire old sequence in this room's own list, including every
-- corner. Never infer ownership from a type, colour or bounding box alone.
local function matches(target,x,y)
  -- ScriptRenderTarget also admits a bare MapPosition. An entity target
  -- must never match by its current coordinates.
  if target.type and target.type~="position" then return false end
  local p=target.position or target
  return p.x and p.y and math.abs(p.x-x)<0.01 and math.abs(p.y-y)<0.01
end
local function old_strip(s,list,first)
  for i=-2,2 do
    local x,h=i*6,8+math.abs(i)*2
    local j=first+6*(i+2)
    local path={x-3,h,x,h-3,x+3,h,x+3,h+6,x-3,h+6,x-3,h}
    for n=0,4 do
      local l,k=list[j+n],2*n+1
      if not (l.valid and l.surface.index==s.surface and l.type=="line" and l.width==6
          and matches(l.from,path[k],path[k+1]) and matches(l.to,path[k+2],path[k+3])) then return false end
    end
    local w=list[j+5]
    if not (w.valid and w.surface.index==s.surface and w.type=="rectangle" and w.filled
        and matches(w.left_top,x-0.9,h+1) and matches(w.right_bottom,x+0.9,h+3)) then return false end
  end
  return true
end
function M.revisit(s)
  if s.sheltered or not s.parent or s.state~="solved" then return end
  local list=s.renders or {}
  for i=1,#list-29 do
    if old_strip(s,list,i) then
      for n=i+29,i,-1 do table.remove(list,n).destroy() end
      shelter(s)
      return
    end
  end
end
return M
