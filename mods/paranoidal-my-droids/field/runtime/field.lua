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
  local found = r.dock.surface.find_entities_filtered{name=state.trees,position=near,radius=6,limit=16}
  local best,b,d = nil,nil,math.huge
  for _,e in ipairs(found) do
    if M.tree_is_eligible(r,e,state) then
      local a=e.position
      local d2=U.dist(near,a)
      if d2<d or d2==d and (a.x<b.x or a.x==b.x and (a.y<b.y or a.y==b.y and e.name<best.name)) then
        best,b,d=e,a,d2
      end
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

-- Slot order of the first wood, not the first specimen or the last required reagent,
-- decides between complete batches. Read the inventory once even with many grades.
function M.batch(inv,mode)
  if not inv then return nil end
  local specimen=mode=="specimen"
  local needed=specimen and 1 or 3
  local groups,order,samples={},{},{}
  for i=1,#inv do
    local s=inv[i]
    if Stock.plain(s,"wood") then
      local q=s.quality.name
      local g=groups[q]
      if not g then
        g={wood={},qty=needed,q=q,count=0}
        groups[q]=g
        order[#order+1]=g
      end
      g.wood[#g.wood+1]=i
      g.count=g.count+s.count
    elseif specimen and Stock.plain(s,C.sample) then
      local q=s.quality.name
      samples[q]=samples[q] or i
    end
  end
  for _,g in ipairs(order) do
    if g.count>=needed and (not specimen or samples[g.q]) then
      return {wood=g.wood,qty=needed,sample=samples[g.q],q=g.q}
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
