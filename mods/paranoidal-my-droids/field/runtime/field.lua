local C = require("field.shared")
local U = require("field.runtime.common")
local Stock = require("field.runtime.stock")
local M = {}

function M.tree_list(state)
  local registry = prototypes.mod_data[C.tree_registry]
  state.trees, state.tree_names = {}, {}
  if not registry then return end
  for _, name in ipairs(registry.data.trees) do
    if prototypes.entity[name] then
      state.trees[#state.trees+1] = name
      state.tree_names[name] = true
    end
  end
end

function M.tree_is_eligible(r,e,state)
  return U.valid(e) and state.tree_names[e.name] and e.health and e.health > 0
    and e.surface.index == r.surface and U.point(e.surface,r.dock.force,e.position)
end

function M.tree(r,state,seek)
  if not seek() then return nil,"seek" end
  if #state.trees == 0 or not U.point(r.dock.surface,r.dock.force,r.job.point) then return nil,"uncharted" end
  local near = r.body.position
  local found = r.dock.surface.find_entities_filtered{name=state.trees,position=near,radius=6,limit=17}
  local best,d = nil, math.huge
  for i=1,math.min(16,#found) do
    local e = found[i]
    if M.tree_is_eligible(r,e,state) then
      local d2 = U.dist(near,e.position)
      local a,b=e.position,best and best.position
      if d2<d or d2==d and (a.x<b.x or a.x==b.x and (a.y<b.y or a.y==b.y and e.name<best.name)) then best,d=e,d2 end
    end
  end
  if not best then return nil,"no-tree" end
  return best
end

function M.tag(r,point,tick)
  local surface, force = game.get_surface(r.surface), game.forces[r.force]
  if not (surface and force and U.point(surface,force,point)) then return end
  local tag = force.add_chart_tag(surface,{position=point,icon={type="item",name=C.sample},
    text="BnL #" .. r.id .. " · " .. math.floor(tick/60) .. " s"})
  if tag then
    if U.valid(r.tag) then r.tag.destroy() end
    r.tag = tag
  end
end

local function indices(inv,name,q)
  local list={}
  local available=0
  for i=1,#inv do
    local s=inv[i]
    if Stock.plain(s,name) and s.quality.name==q then
      list[#list+1]=i
      available=available+s.count
    end
  end
  return list,available
end

function M.batch(inv,mode)
  if not inv then return nil end
  local needed=mode=="specimen" and 1 or 3
  local examined={}
  for i=1,#inv do
    local s=inv[i]
    if Stock.plain(s,"wood") then
      local q=s.quality.name
      if not examined[q] then
        examined[q]=true
        local wood,n=indices(inv,"wood",q)
        if n>=needed then
          if mode~="specimen" then return {wood=wood,qty=needed,q=q} end
          local specimens,m=indices(inv,C.sample,q)
          if m>=1 then return {wood=wood,qty=1,sample=specimens[1],q=q} end
        end
      end
    end
  end
end

function M.take_batch(input,private,batch)
  local remaining=batch.qty
  for _,i in ipairs(batch.wood) do
    local n=math.min(input[i].count,remaining)
    if not Stock.take(input[i],private[1],n) then return false end
    remaining=remaining-n
    if remaining==0 then break end
  end
  return remaining==0 and (not batch.sample or Stock.take(input[batch.sample],private[2],1))
end

return M
