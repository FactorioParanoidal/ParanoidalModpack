-- Untie a live heptagram. The same segments used to draw the conductor
-- locate every real intersection; endpoints are never short circuits.
local A=require("legendary.afterglow")
local M={name="stormwire",tier="citadel",size=64,relic="pd-relic-leyden"}
local function cross(a,b,c,d)
  local x,y,u,v=b.x-a.x,b.y-a.y,d.x-c.x,d.y-c.y
  local det=x*v-y*u
  if math.abs(det)<0.001 then return end
  local i,j=c.x-a.x,c.y-a.y
  local t,r=(i*v-j*u)/det,(i*y-j*x)/det
  if t>0.001 and t<0.999 and r>0.001 and r<0.999 then return {x=a.x+t*x,y=a.y+t*y} end
end
function M.layout(plan,s)
  A.floor(plan)
  local d=s.data
  d.posts,d.numbers,d.swaps={},{},0
  local step,offset=plan.rng.next(2,3),plan.rng.next(0,6)
  for i=1,7 do
    local a=i*math.pi*2/7
    local x,y=math.floor(19*math.sin(a)),math.floor(-19*math.cos(a))
    plan:disc("refined-concrete",x,y,3.5)
    plan:lever(tostring(i),x,y)
    d.posts[i]={x=x+0.5,y=y+0.5}; d.numbers[i]=(i*step+offset)%7+1
  end
end
local function wire(s)
  local d=s.data; local by={}
  for i,post in ipairs(d.posts) do
    by[d.numbers[i]]=post
    d.numerals[i].text=tostring(d.numbers[i])
    d.numerals[i].color=d.chosen==i and A.gold or A.white
  end
  d.crossings={}
  for i,a in ipairs(by) do
    local b=by[i%7+1]
    local l=d.lines[i]
    l.from,l.to=a,b
    for j=i+2,7 do
      local hit=cross(a,b,by[j],by[j%7+1])
      if hit then d.crossings[#d.crossings+1]=hit end
    end
  end
  for i,ring in ipairs(d.scars) do
    local pos=d.crossings[i]
    ring.visible=not not pos
    if pos then ring.target=pos end
  end
  d.cursor.visible=d.chosen~=nil
  if d.chosen then d.cursor.target=d.posts[d.chosen] end
end
function M.built(s)
  local d=s.data
  d.numerals,d.lines,d.scars={},{},{}
  for i,pos in ipairs(d.posts) do
    d.numerals[i]=A.label(s,pos.x,pos.y-2.2,"",A.white,2.1)
    d.lines[i]=A.line(s,0,0,0,1,A.ice,7)
  end
  -- Seven nonadjacent pairs per two edges, 7*(7-3)/2 at most.
  for i=1,14 do d.scars[i]=A.disc(s,0,0,2.3,A.rose,true) end
  d.cursor=A.disc(s,0,0,3,A.gold,true)
  wire(s)
end
function M.lever(s,key,p,e)
  local d,i=s.data,tonumber(key)
  local j=d.chosen
  if j then
    if j~=i then
      d.numbers[i],d.numbers[j]=d.numbers[j],d.numbers[i]; d.swaps=d.swaps+1
    end
    d.chosen=nil
  else d.chosen=i end
  wire(s)
  if #d.crossings==0 then return A.finish(s,p) end
  A.retry(s,key,e)
end
function M.tick(s,ctx,K)
  local d=s.data
  if not d.next then d.next=ctx.tick+K.ticks(6) end
  local warn=d.next-ctx.tick<=120
  if d.warn~=warn then
    d.warn=warn
    for _,l in ipairs(d.lines) do l.color=warn and A.rose or A.ice end
    for _,ring in ipairs(d.scars) do ring.filled=warn end
  end
  if ctx.tick<d.next then return end
  d.next=ctx.tick+K.ticks(6)
  for _,pos in ipairs(d.crossings) do K.effect(s,"pd-ruins-city-flash",pos) end
  for _,p in ipairs(ctx.players) do
    local near=false
    for _,pos in ipairs(d.crossings) do
      local distance=K.dist(p.pos,pos)
      if distance<8 then near=true end
      if distance<2.3 then K.damage(p.char,85,"electric"); break end
    end
    if near then A.cue(p.player,"arc") end
  end
end
function M.hud(s,p,flow,K)
  local d=s.data
  K.station(flow,A.msg("stormwire-hud",#d.crossings,d.chosen and d.numbers[d.chosen] or "—",K.clock((d.next or s.clock)-s.clock)))
end
function M.solved(s)
  local d=s.data
  for i,a in ipairs(d.posts) do
    local b=d.posts[i%7+1]
    A.line(s,a.x,a.y,b.x,b.y,A.mint,8); A.star(s,a.x,a.y,1.8,A.gold)
    A.line(s,a.x,a.y,-a.x*0.36,-a.y*0.36,A.ice,3)
  end
  A.disc(s,0,0,6.6,A.gold,true); A.label(s,0,0,A.msg("stormwire-count",d.swaps),A.white)
  A.signature(s)
end
return M
