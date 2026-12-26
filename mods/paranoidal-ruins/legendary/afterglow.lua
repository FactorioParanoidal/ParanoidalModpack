-- The city at 25:00. Scenery is kept by the site, not a second render loop.
-- Coordinates below are local; each new kind uses the normal south porch.
local K = require("legendary.kit")
local victory = require("legendary.victory")
local audio = require("scripts.city-audio")
local A = {
  cue = audio.detail,
  ice = {0.39, 0.9, 1}, gold = {1, 0.75, 0.25}, rose = {1, 0.29, 0.36},
  mint = {0.38, 1, 0.63}, fog = {0.3, 0.47, 0.62, 0.65}, ink = {0.04, 0.07, 0.14},
  violet = {0.73, 0.52, 1}, white = {1, 0.97, 0.84},
}
function A.msg(key, ...) return {"pd-afterglow." .. key, ...} end
function A.floor(plan, tile)
  plan:fill(tile or "lab-dark-1", -32, -32, 31, 31)
  plan:wall_ring(-32, -32, 31, 31, {{-2,31},{-1,31},{0,31},{1,31}})
  plan:fill("refined-hazard-concrete-left", -2, 29, 1, 31)
  plan:vault(24, 26)
end

function A.line(s,x,y,u,v,c,width,dash)
  return K.keep(s,rendering.draw_line{surface=s.surface,from=K.abs(s,x,y),to=K.abs(s,u,v),
    color=c,width=width or 4,dash_length=dash,gap_length=dash,draw_on_ground=true},true)
end
function A.path(s,points,c,width)
  for i=3,#points,2 do A.line(s,points[i-2],points[i-1],points[i],points[i+1],c,width) end
end
function A.disc(s,x,y,r,c,outline)
  return K.circle(s,K.abs(s,x,y),r,c,nil,not outline,true)
end
function A.box(s,x,y,w,h,c,outline)
  return K.keep(s,rendering.draw_rectangle{surface=s.surface,left_top=K.abs(s,x-w/2,y-h/2),
    right_bottom=K.abs(s,x+w/2,y+h/2),color=c,filled=not outline,width=4,draw_on_ground=true},true)
end
function A.label(s,x,y,text,c,scale)
  return K.text(s,K.abs(s,x,y),text,c or A.white,scale or 1.4,nil,true)
end
function A.star(s,x,y,r,c)
  A.line(s,x-r,y,x+r,y,c,3); A.line(s,x,y-r,x,y+r,c,3)
  A.disc(s,x,y,r*0.24,c)
end
function A.burst(s,x,y,r,c)
  for i=1,12 do
    local a=i*math.pi/6
    local dx,dy=r*math.cos(a),r*math.sin(a)
    K.line(s,K.abs(s,x+dx*0.65,y+dy*0.65),K.abs(s,x+dx,y+dy),c,36,5)
  end
end
-- A street sign visible before the player commits to a hall. Keep the
-- centre clear for the actual relic; the outline hints at the controls.
local signs={
  orrery={{-6,1,-3,-1,2,-2.5,6,-2,3,0,-2,1.5,-6,1}},
  loom={{0,0,-6,-3.5,-5,0,-3,1,-4,3.5,0,1,4,3.5,3,1,5,0,6,-3.5,0,0}},
  fold={{-5,3,-5,-3,5,-3,5,3,-5,3,-2,0},{-5,-3,0,1,5,-3},{2,0,5,3}},
  abyss={{-6,-1,-4,1,-2,-1,0,1,2,-1,4,1,6,-1},{-4,2,-2,3,0,2,2,3,4,2}},
  flock={{-6,1,-4,2,-2,1},{-2,-3,0,-2,2,-3},{2,1,4,2,6,1}},
  stormwire={{-4,-3,5,1,-5,3,0,-4,5,3,-5,1,4,-3}},
  breath={{-6,0,-4,0,-3,-2,-2,3,0,-3.5,2,3,3,-2,4,0,6,0}},
  terminus={{-6,3,-3,-2,3,-2,6,3},{-4,0,4,0},{-5,1.5,5,1.5},{-6,3,6,3}},
  sunwell={{-6,3,6,3},{-6,1,6,1},{-5,-1,-6,-2},{5,-1,6,-2},{0,-3,0,-4}},
  titan={{-6,0,-3,-2.5,0,-3,3,-2.5,6,0,3,2.5,0,3,-3,2.5,-6,0}},
}
function A.sign(home,tint)
  local paths=signs[home.kind]
  if not paths then return false end
  for _,points in ipairs(paths) do A.path(home,points,tint,6) end
  if home.kind=="orrery" then
    for i,x in ipairs({-4,0,4}) do A.disc(home,x,-0.4*x-0.6,0.65,({A.gold,A.ice,A.violet})[i]) end
  elseif home.kind=="titan" then A.disc(home,0,0,2,A.rose,true)
  elseif home.kind=="sunwell" then A.disc(home,0,0,2.6,A.gold,true) end
  return true
end

function A.finish(s,p,detail)
  local ending=A.msg(s.kind.."-end")
  s.result=detail and {"",ending,"\n",detail} or ending
  K.say(s,s.result)
  K.solve(s,p)
end

-- The windows are a message. Reconstruct it from existing receipts: only
-- entered teams can read their own line; shows, repeat rounds and late
-- visitors do not give extra letters. Force merges already fold the teams.
local windows={"orrery","loom","fold","abyss","flock","stormwire","breath","terminus","sunwell","titan"}
function A.transmission(sites,force)
  local known={}
  for _,site in pairs(sites) do
    if victory.won_at(site,force,sites) then known[site.kind]=true end
  end
  local letters,count={""},0
  for i,name in ipairs(windows) do
    letters[i+1]=known[name] and A.msg("window-"..i) or "·"
    if known[name] then count=count+1 end
  end
  if count>0 then return A.msg(count==#windows and "dawn" or "signal",letters,count),known,count end
end

-- A second life for the drawing after settlement. When a team returns to
-- the real street it sees one more window lit in the sleeping skyline.
function A.signature(s)
  A.label(s,0,26,s.result,A.white,1.15)
  A.burst(s,0,0,25,A.gold)
  -- The temporary game objects were cleared by S.solve. Release references
  -- to those objects too, retaining the permanent mural in s.renders.
  s.data={}
  for id in pairs(victory.teams(s) or {}) do
    local force=game.forces[id]
    local line=A.transmission(storage.legend.sites,id)
    if force and line then force.print(line, audio.notice(s)) end
  end
end

-- Start the 90 seconds on a successful return, not while the party is
-- still looking at the mural. Never stack projections by spamming exit.
function A.street(home,force)
  if not signs[home.kind] or home.state~="solved"
      or not victory.won_at(home,force.index,storage.legend.sites) then return end
  local until_tick=home.skyline_until or {}
  if (until_tick[force.index] or 0)>game.tick then return end
  local _,known,count=A.transmission(storage.legend.sites,force.index)
  if not known then return end
  local ttl=5400
  home.skyline_until=until_tick
  until_tick[force.index]=game.tick+ttl
  local function at(x,y) return K.abs(home,x,y) end
  local function glow(draw,params)
    params.surface,params.forces,params.time_to_live=home.surface,{force},ttl
    draw(params)
  end
  local function rect(x,y,u,v,c)
    glow(rendering.draw_rectangle,{left_top=at(x,y),right_bottom=at(u,v),filled=true,color=c})
  end
  if count==#windows then
    -- With the last letter the clock advances and the sun rises behind
    -- the roofs. No permanent light source, objects or per-tick effects.
    for i,c in ipairs({A.rose,A.gold,A.white}) do
      glow(rendering.draw_circle,{target=at(0,11.4),radius=4.8-i*0.65,filled=true,color=c})
    end
    for i=0,3 do rect(-9,11+i*0.7,9,11.25+i*0.7,A.ink) end
    glow(rendering.draw_text,{target=at(0,8.5),text="25:01",color=A.ink,scale=1.25,alignment="center"})
  end
  for i,name in ipairs(windows) do
    local x,y=(i-5.5)*1.6,12-(i*7%5)*0.45
    rect(x-0.77,y,x+0.77,14,A.ink)
    if known[name] then
      for j=-1,1 do rect(x+0.4*j-0.12,13.4,x+0.4*j+0.12,13.72,A.gold) end
    end
    glow(rendering.draw_text,{target=at(x,y+0.75),alignment="center",vertical_alignment="middle",
      text=known[name] and A.msg("window-"..i) or "·",color=known[name] and A.gold or A.fog,scale=1.5})
  end
end
function A.retry(s,key,e)
  local x,y=K.rel(s,e.position)
  K.relever(s,key,x,y)
end
return A
