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

-- A forest across a chart boundary can fill the first query with unusable
-- candidates. Only in that case, visit up to nine cells under the same budget.
local sectors = {{0,0},{-4,0},{0,-4},{4,0},{0,4},{-4,-4},{4,-4},{4,4},{-4,4}}
function M.tree(r,state,seek)
  if not seek() then return nil,"seek" end
  local j = r.job
  local near = j.point
  if not U.point(r.dock.surface,r.dock.force,near) then return nil,"uncharted" end
  if #state.trees==0 then return nil,"no-tree" end
  local filter = {name=state.trees,limit=16}
  if j.sector then
    local delta=sectors[j.sector]
    local x,y=near.x+delta[1],near.y+delta[2]
    filter.area={{x-2,y-2},{x+2,y+2}}
  else
    filter.position,filter.radius=near,6
  end
  local found = r.dock.surface.find_entities_filtered(filter)
  local best,b,d = nil,nil,math.huge
  for _,e in ipairs(found) do
    if M.tree_is_eligible(r,e,state) then
      local a=e.position
      local d2=U.dist(near,a)
      if d2<=36 and (d2<d or d2==d and (a.x<b.x or a.x==b.x and (a.y<b.y or a.y==b.y and e.name<best.name))) then
        best,b,d=e,a,d2
      end
    end
  end
  if best then return best end
  if not j.sector and #found<16 then return nil,"no-tree" end
  if j.sector and #found==16 then j.dense=true end
  if j.sector==#sectors then return nil,j.dense and "dense-grove" or "no-tree" end
  j.sector=(j.sector or 0)+1
  return nil,"seek"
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

-- One primary input, optionally paired with a sealed cutting of the same grade.
-- A kit already costs two wood: the specimen path recovers six, not eight MJ.
M.recipes = {
  wood={input="wood",qty=3,product=C.fiber,count=4,duration=720,reason="assay-wood"},
  specimen={input="wood",qty=1,sample=true,product=C.fiber,count=6,duration=480,reason="assay-sample"},
  nursery={input=C.soil,qty=1,sample=true,product=C.seedling,count=4,duration=720,reason="rooting"},
}

-- Scripted production never passes through IC's crafting scheduler. Where its
-- anti-duplication ledger covers seedlings, don't copy a higher grade, repair a
-- defect or silently downgrade the owner's supplies. Leave those stacks intact.
local policy = prototypes.mod_data["ic-normal-result"]
M.standard_seedlings = policy and policy.data.recipes["bi-seedling-1"] or false
local function usable(mode,quality)
  return mode~="nursery" or not M.standard_seedlings or
    (quality.level==0 and not quality.name:match("^ic%-defect%-%d+$"))
end

function M.demand(mode,stack)
  local recipe=M.recipes[mode]
  if not recipe or not (stack.name==recipe.input or recipe.sample and stack.name==C.sample) then
    return nil,"wrong-supply"
  end
  if not usable(mode,stack.quality) then return nil,"nursery-grade" end
  local primary=stack.name==recipe.input
  local partner=recipe.sample and (primary and C.sample or recipe.input) or nil
  return primary and recipe.qty or 1,nil,partner
end

-- Slot order of the first primary input decides between complete batches.
function M.batch(inv,mode)
  local recipe=M.recipes[mode]
  if not (inv and recipe) then return nil end
  local needed=recipe.qty
  local groups,order,samples={},{},{}
  local blocked
  for i=1,#inv do
    local s=inv[i]
    if s.valid_for_read and (s.name==recipe.input or recipe.sample and s.name==C.sample) and not usable(mode,s.quality) then
      blocked="nursery-grade"
    elseif Stock.plain(s,recipe.input) then
      local q=s.quality.name
      local g=groups[q]
      if not g then
        g={slots={},qty=needed,q=q,count=0}
        groups[q]=g
        order[#order+1]=g
      end
      g.slots[#g.slots+1]=i
      g.count=g.count+s.count
    elseif recipe.sample and Stock.plain(s,C.sample) then
      local q=s.quality.name
      samples[q]=samples[q] or i
    end
  end
  for _,g in ipairs(order) do
    if g.count>=needed and (not recipe.sample or samples[g.q]) then
      g.sample=samples[g.q]
      return g
    end
  end
  return nil,blocked
end

function M.take_batch(input,private,batch)
  local remaining=batch.qty
  for _,i in ipairs(batch.slots) do
    local n=math.min(input[i].count,remaining)
    if not Stock.take(input[i],private[1],n) then return false end
    remaining=remaining-n
    if remaining==0 then break end
  end
  return remaining==0 and (not batch.sample or Stock.take(input[batch.sample],private[2],1))
end

function M.convert(private, job)
  local recipe=M.recipes[job.mode]
  if not recipe then return false end
  local a,b=private[1],private[2]
  if not Stock.plain(a,recipe.input) or a.count~=recipe.qty or not usable(job.mode,a.quality) then return false end
  if recipe.sample and (not Stock.plain(b,C.sample) or b.count~=1) then return false end
  return Stock.convert(private,recipe.sample and {1,2} or {1},3,recipe.product,recipe.count,job.q)
end

return M
