-- Pure model shared by the editor, blueprint reader and running reactor.
local D=require('__Paranoidal-Nuclear__.controls.desk')
local M={names={'nuclear-reactor','bob-nuclear-reactor-2','bob-nuclear-reactor-3'},tiers={},roles={'fuel','cool','rod','reflect','empty'}}
local clamp=function(x,a,b) return math.max(a,math.min(b,x)) end
local function bank(t,p)
  local x=p.x+p.y*.5
  if t==3 then return x<-.5 and 1 or x>.5 and 3 or 2 end
  return t==2 and x>0 and 2 or 1
end
function M.stock(t)
  local counts={fuel=0,cool=0,rod=0,reflect=t-1}
  for _,role in ipairs(D.preset(t)) do if counts[role] then counts[role]=counts[role]+1 end end
  return counts
end
function M.default(t,preset)
  return {tier=t,layout=D.preset(t,preset),depth={50,50,50},mode=preset=='economy' and 'economy' or 'auto'}
end
local unlocks={'nuclear-power','angels-thorium-power','angels-fusion-power-1'}
function M.program(b,key)
  local tech=key=='power' and unlocks[b.tier] or key=='economical' and 'nuclear-fuel-reprocessing'
  if tech and b.entity.surface.name~='pnuc-mk'..b.tier..'-test-site' then
    local research=b.entity.force.technologies[tech]
    if research and research.enabled and not research.researched then return nil,research.localised_name end
  end
  return M.default(b.tier,key=='economical' and 'economy' or key)
end
function M.remaining(s)
  local stock=M.stock(s.tier)
  for _,role in ipairs(s.layout) do if role~='empty' then stock[role]=stock[role]-1 end end
  return stock
end
function M.valid(s,t)
  if not M.names[t] or type(s)~='table' or s.tier~=t or type(s.layout)~='table' or type(s.depth)~='table'
    or not (s.mode=='auto' or s.mode=='economy' or s.mode=='manual') or #s.layout~=#D.geometry(t) then return false end
  local remaining=M.stock(t)
  for i=1,#D.geometry(t) do
    local role=s.layout[i]
    if role~='empty' then
      if type(role)~='string' or not remaining[role] or remaining[role]==0 then return false end
      remaining[role]=remaining[role]-1
    end
  end
  for g=1,t do
    local d=s.depth[g]
    if type(d)~='number' or d%1~=0 or d<0 or d>100 then return false end
  end
  return true
end
-- Blueprint tags can include arbitrary nested data. Only retain the bounded
-- fields used by the model, including on re-export and settings paste.
function M.settings(s)
  local clean={tier=s.tier,mode=s.mode,layout={},depth={}}
  for i=1,#D.geometry(s.tier) do clean.layout[i]=s.layout[i] end
  for g=1,s.tier do clean.depth[g]=s.depth[g] end
  return clean
end
local function scan(s)
  local t=s.tier
  local grid=D.geometry(t)
  local c={cells={},groups={},depth={},worst=0,sector=0,hot=0,score=0,output=0}
  for i=1,t do c.groups[i]={limit=0,peak=0,weight=0} end
  for i,p in ipairs(grid) do
    local g=bank(t,p)
    local a={group=g,stress=0,weight=0}
    c.cells[i]=a
    if s.layout[i]=='fuel' then
      local n={fuel=0,cool=0,rod=0,reflect=0,empty=0}
      for _,j in ipairs(p.near) do local r=s.layout[j];n[r]=n[r]+1 end
      -- Cooling removes local stress. Reflectors improve yield, but cost a socket.
      a.load=.40+.18*n.fuel+.085*n.reflect-.205*n.cool
      a.rods=n.rod
      a.weight=1+.09*n.fuel+.27*n.reflect+.06*n.cool
      local group=c.groups[g]
      group.peak=math.max(group.peak,a.load-.08*n.rod)
      group.weight=group.weight+a.weight
    end
  end
  for g,q in ipairs(c.groups) do
    local suggested=clamp(35+math.max(0,q.peak-.70)*110,35,95)
    c.depth[g]=s.mode=='manual' and s.depth[g] or math.floor(suggested+.5)
  end
  for i,a in ipairs(c.cells) do if a.weight>0 then
    local depth=c.depth[a.group]/100
    a.stress=math.max(0,a.load-depth*(.36+.13*a.rods))
    if a.stress>c.worst then c.worst=a.stress;c.sector=i end
    if a.stress>.8 then c.hot=c.hot+1 end
    local q=c.groups[a.group]
    a.contribution=a.weight*(1-depth*.55)*math.max(.25,1-math.max(0,a.stress-.55)*1.6)
    q.limit=q.limit+a.contribution
  end end
  for _,q in ipairs(c.groups) do c.score=c.score+q.limit end
  return c
end
local baseline={}
for t,name in ipairs(M.names) do M.tiers[name]=t;baseline[t]=scan(M.default(t)).score end
function M.evaluate(s)
  local c=scan(s)
  local ratio=c.score/baseline[s.tier]
  c.trip=s.mode=='manual' and c.worst>=1.05
  local derate=clamp(1-(c.worst-.93)*2,0,1)
  c.duty=c.trip and 0 or math.min(1,ratio)*derate
  local gain=clamp((ratio-1)*1.65,0,.50)
  -- Split one efficiency budget: heat OR longer fuel life, never two multipliers.
  c.boost=s.mode=='economy' and 0 or gain
  c.saving=s.mode=='economy' and gain/(1+gain) or 0
  c.output=c.duty*(1+c.boost)
  c.efficiency=c.duty>0 and (1+c.boost)/(1-c.saving) or 0
  return c
end
return M
