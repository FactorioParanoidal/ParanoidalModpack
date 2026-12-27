-- Weave in two directions. Generate by unweaving the real image; every
-- board therefore has a solution, including the complementary thread set.
local A=require("legendary.afterglow")
local M={name="loom",tier="trial",size=64,relic="pd-relic-shuttle"}
local pattern={"10001","11011","01110","11011","10001"}
local function at(i) return (i-3)*5+0.5 end
local function wanted(x,y) return pattern[y]:sub(x,x)=="1" end
function M.layout(plan,s)
  A.floor(plan,"lab-dark-2")
  local d=s.data
  d.rows,d.cols,d.moves={},{},0
  for _,threads in ipairs({d.rows,d.cols}) do
    local count=plan.rng.next(2,3)
    for i=1,5 do threads[i]=i<=count end
    plan.rng.shuffle(threads)
  end
  for i=1,5 do
    local j=at(i)-0.5
    plan:fill("lab-dark-1",j-1,-21,j+1,19)
    plan:fill("lab-dark-1",-19,j-1,21,j+1)
    plan:lever("r"..i,-16,j); plan:lever("c"..i,j,16)
  end
end
local function refresh(s)
  local d,n=s.data,0
  for i,cell in ipairs(d.cells) do
    local x,y=(i-1)%5+1,math.ceil(i/5)
    local correct=d.rows[y]==d.cols[x]
    cell.color=correct==wanted(x,y) and A.gold or A.ink
    if correct then n=n+1 end
  end
  d.matches=n
end
function M.built(s)
  local d=s.data; d.cells={}
  for i=1,5 do
    A.line(s,-16,at(i),19,at(i),A.violet,5)
    A.line(s,at(i),16,at(i),-19,A.ice,5)
  end
  for y=1,5 do for x=1,5 do
    d.cells[#d.cells+1]=A.box(s,at(x),at(y),3.7,3.7,A.ink)
    if wanted(x,y) then A.disc(s,at(x),at(y),1.25,A.white,true) end
  end end
  refresh(s)
end
function M.lever(s,key,p,e)
  local d=s.data
  local t=key:sub(1,1)=="r" and d.rows or d.cols
  local i=tonumber(key:sub(2)); t[i]=not t[i]
  if d.moves then d.moves=d.moves+1 end -- no invented total in an ongoing old weave
  refresh(s)
  if d.matches==25 then A.finish(s,p) else A.retry(s,key,e) end
end
function M.hud(s,p,flow,K) K.station(flow,A.msg("loom-hud",s.data.matches)) end
function M.solved(s)
  -- The punch card becomes stained glass, with an eye in each wing.
  for _,k in ipairs({-1,1}) do
    local wing={0,-1,k*8,-11,k*22,-17,k*19,-3,k*11,2,k*17,8,k*14,16,k*5,10,0,-1}
    A.path(s,wing,A.gold,10)
    for i=3,#wing-2,2 do A.line(s,0,0,wing[i],wing[i+1],A.violet,5) end
    A.disc(s,k*12,-6,4,A.ice); A.disc(s,k*12,-6,2.4,A.ink)
    A.star(s,k*12,-6,1.4,A.white)
    A.path(s,{0,-5,k*2,-10,k*5,-12},A.gold,6)
  end
  A.line(s,0,-6,0,8,A.white,26); A.signature(s)
end
return M
