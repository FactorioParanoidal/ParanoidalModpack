-- Gravity sorting office. All parcels fall together, including ones already
-- on stamps. Rotate the whole solvable board, not the controls, per address.
local A=require("legendary.afterglow")
local M={name="fold",tier="trial",size=64,relic="pd-relic-letterbox"}
local directions={N={0,-1},E={1,0},S={0,1},W={-1,0}}
local function cell(x,y) return x+5*y+1 end
local function point(i) return ((i-1)%5-2)*4.5,(math.ceil(i/5)-2)*4.5-8 end
local function orient(d,x,y)
  if d.mirror then x=4-x end
  for _=1,d.turn do x,y=4-y,x end
  return cell(x,y)
end
local function reset(d)
  d.parcels={orient(d,0,4),orient(d,2,2),orient(d,4,0)}; d.moves=0
end
function M.layout(plan,s)
  A.floor(plan)
  local d=s.data
  d.turn,d.mirror=plan.rng.next(0,3),plan.rng.chance(0.5)
  d.stops,d.stamps={},{}
  for _,p in ipairs({{1,1},{3,2},{1,3},{4,3}}) do d.stops[orient(d,p[1],p[2])]=true end
  for _,p in ipairs({{0,0},{3,3},{4,4}}) do d.stamps[orient(d,p[1],p[2])]=true end
  reset(d)
  for k,v in pairs(directions) do plan:lever(k,v[1]*4,16+v[2]*4) end
  plan:lever("reset",11,16)
end
local function refresh(s)
  local d=s.data; d.filled=0
  for i,n in ipairs(d.parcels) do
    local x,y=point(n); local letter=d.post[i]
    letter.paper.left_top,letter.paper.right_bottom={x-1.35,y-0.9},{x+1.35,y+0.9}
    letter.paper.color=d.stamps[n] and A.mint or A.gold
    letter.left.from,letter.left.to={x-1.35,y-0.9},{x,y+0.2}
    letter.right.from,letter.right.to={x,y+0.2},{x+1.35,y-0.9}
    if d.stamps[n] then d.filled=d.filled+1 end
  end
end
function M.built(s)
  local d=s.data
  for n=1,25 do
    local x,y=point(n)
    A.box(s,x,y,4.2,4.2,d.stops[n] and A.fog or A.ink)
    if d.stamps[n] then A.disc(s,x,y,1.8,A.mint,true) end
    if d.stops[n] then A.label(s,x,y,"X",A.ink,2) end
  end
  for k,v in pairs(directions) do A.label(s,v[1]*4+0.5,14.4+v[2]*4,k,A.ice) end
  A.label(s,11.5,14.4,A.msg("fold-reset"),A.rose)
  d.post={}
  for i=1,3 do
    d.post[i]={paper=A.box(s,0,0,2.7,1.8,A.gold),left=A.line(s,0,0,1,1,A.ink),right=A.line(s,0,0,1,1,A.ink)}
  end
  refresh(s)
end
local function slide(d,dx,dy)
  -- One grid step per pass, in any iteration order. Four passes suffice
  -- for a free parcel; allow another two for its two neighbours to vacate.
  local occupied={}
  for _,n in ipairs(d.parcels) do occupied[n]=true end
  for _=1,6 do
    local moved=false
    for i,n in ipairs(d.parcels) do
      local x,y=(n-1)%5+dx,math.floor((n-1)/5)+dy
      local m=cell(x,y)
      if x>=0 and x<5 and y>=0 and y<5 and not (d.stops[m] or occupied[m]) then
        occupied[n],occupied[m],d.parcels[i]=nil,true,m; moved=true
      end
    end
    if not moved then break end
  end
end
function M.lever(s,key,p,e,K)
  local d=s.data
  if key=="reset" then reset(d) else
    local old={table.unpack(d.parcels)}
    slide(d,table.unpack(directions[key])); d.moves=d.moves+1
    for i,n in ipairs(d.parcels) do
      if old[i]~=n then
        local x,y=point(old[i]); local u,v=point(n)
        K.line(s,{x,y},{u,v},A.gold,28,8)
      end
    end
  end
  refresh(s)
  if d.filled==3 then A.finish(s,p) else A.retry(s,key,e) end
end
function M.hud(s,p,flow,K) K.station(flow,A.msg("fold-hud",s.data.filled,s.data.moves)) end
function M.solved(s)
  A.box(s,0,2,34,19,A.ice,true)
  A.path(s,{-17,-7,0,-19,17,-7,0,4,-17,-7},A.white,9)
  A.path(s,{-17,11,0,0,17,11},A.ice,7)
  A.disc(s,0,3,2,A.rose); A.label(s,0,3,"25",A.white)
  A.label(s,0,-6,A.msg("fold-post",s.data.moves),A.gold)
  A.signature(s)
end
return M
