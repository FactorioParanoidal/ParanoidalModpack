-- Three distress whistles under a black sea. Each ping is a circle of
-- possible positions for ONE whistle, never a bearing or a map marker.
local A=require("legendary.afterglow")
local M={name="abyss",tier="trial",size=64,relic="pd-relic-trench"}
function M.layout(plan,s)
  A.floor(plan)
  plan:disc("lab-dark-2",0,0,27); plan:disc("lab-dark-1",0,0,26)
  local d=s.data
  d.targets,d.index,d.pings,d.count={},1,{},0
  local angle=plan.rng.next()*math.pi*2
  for i=1,3 do
    local a=angle+i*2*math.pi/3; local r=plan.rng.next(10,21)
    d.targets[i]={x=r*math.cos(a),y=r*math.sin(a)}
  end
end
function M.built(s)
  for i=1,24 do
    local a=i*math.pi/12
    A.line(s,25*math.cos(a),25*math.sin(a),27*math.cos(a),27*math.sin(a),A.ice,4)
  end
  for i=-2,2 do
    A.line(s,i*9,-22,i*9,22,A.fog,1,0.3); A.line(s,-22,i*9,22,i*9,A.fog,1,0.3)
  end
  A.label(s,0,24,A.msg("abyss-call"),A.ice)
end
function M.hud(s,p,flow,K)
  local d=s.data
  K.station(flow,A.msg("abyss-hud",d.index,d.last or "—"),"ping",A.msg("abyss-ping"))
end
local function forget(list)
  for _,o in ipairs(list) do if o.valid then o.destroy() end end
end
-- Reuse three slots: an indefinite number of pings cannot grow the save.
function M.action(s,p,action,K)
  local d,at=s.data,p.physical_position
  if action~="ping" or not K.inside(s,at,0) or (d.ready or 0)>s.clock then return end
  d.ready=s.clock+30
  local target=d.targets[d.index]; local dist=K.dist(at,target)
  d.count=d.count+1
  if dist<=2.5 then
    for _,pair in ipairs(d.pings) do forget(pair) end
    d.pings,d.last,d.slot={},nil,nil
    A.burst(s,target.x,target.y,5,A.mint)
    A.star(s,target.x,target.y,2,A.gold)
    d.index=d.index+1
    if d.index>3 then A.finish(s,p) else K.say(s,A.msg("abyss-found",d.index-1)) end
    return
  end
  -- The return takes longer out in deep water. Never give away a bearing.
  A.cue(p,dist<=16 and "echo-near" or "echo-far")
  d.last=math.floor(dist*10+0.5)/10
  local i=(d.slot or 0)%3+1; d.slot=i
  local c=({A.ice,A.gold,A.violet})[i]
  local pair=d.pings[i]
  if pair then
    pair[1].target,pair[1].radius,pair[1].visible=at,dist,true
    pair[2].target,pair[2].visible=at,true
  else
    -- Kept until a capture; clear the three references on capture too.
    d.pings[i]={A.disc(s,at.x,at.y,dist,c,true),A.disc(s,at.x,at.y,0.5,c)}
  end
  K.float(s,at,A.msg("abyss-range",d.last),c)
end
function M.solved(s)
  -- The answer was never a wreck. Draw the animal, calf and soundings.
  for _,pair in ipairs({{0,0,1},{5,12,0.42}}) do
    local x,y,k=table.unpack(pair)
    local outline={-23,-6,-17,-4,-12,0,-6,-4,4,-8,15,-8,21,-4,22,1,19,5,8,7,-5,5,-12,2,-17,5,-23,6,-19,0,-23,-6}
    for i=1,#outline,2 do outline[i],outline[i+1]=x+k*outline[i],y+k*outline[i+1] end
    A.path(s,outline,A.ice,k*7); A.disc(s,x+14*k,y,0.72*k,A.gold)
    A.path(s,{x+4*k,y+2*k,x-4*k,y+9*k,x+9*k,y+4*k},A.mint,k*6)
  end
  for i=1,3 do A.disc(s,13-i*1.6,-8-i*3,i*0.52,A.ice,true) end
  A.signature(s)
end
return M
