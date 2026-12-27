-- Straight-line comparisons of explicit, team-owned choices, not a rail solver.
-- No station configuration, path requests, train schedules or district commands.
local ledger=require("runtime.ledger")
local report=require("runtime.report")
local S=require("runtime.samples")
local P={}
local function L(k,...) return {"rso-log."..k,...} end
local function distance(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2) end
local function round(x) return math.floor(x+0.5) end
local function own(c,e)
  local p=c.player
  return p.valid and e and e.valid and p.force.index==c.book.force and p.surface==c.surface
    and e.force==p.force and e.surface==c.surface
end
local function available(iface,method)
  local api=remote.interfaces[iface]
  return api and api[method]
end
local function read(iface,method,key)
  if not available(iface,method) then return end
  local ok,data=pcall(remote.call,iface,method,key)
  if ok and type(data)=="table" then return data end
end
local function unsigned(n) return type(n)=="number" and n>=0 and n<math.huge end
local TRAIN="OverloadedTrainsSimple-reforged"
local function train(c,link)
  local e=link.entity
  if not own(c,e) then return end
  local t=e.train
  if not t or not t.valid or t.id~=link.id then return end
  local data=read(TRAIN,"describe_train",link.id)
  if not (data and own(c,e) and t.valid and e.train==t and data.train_id==t.id and unsigned(data.slots)
    and unsigned(data.fluid) and unsigned(data.mass)) then return end
  return L("train-info",t.id,string.format("%.1f",data.slots),round(data.fluid),round(data.mass))
end
local function power(c,e)
  if not own(c,e) then return end
  local member=read("ppd","get",e.unit_number)
  if not (member and member.did and own(c,e)) then return end
  local district=read("ppd","district",member.did)
  if not (district and type(district.status)=="string" and own(c,e)) then return end
  local k=district.status
  if k=="limit" or k=="noinput" or k=="nowire_in" or k=="nowire_out" then return L("district-"..k) end
  if member.noin==true then return L("member-shortage") end
  return L("power-info",report.gps(c.surface,e.position),{"?",{"ppd-status."..k},k})
end
local function readings(c,parent,plan)
  local u=c.ui
  local f=u.line(parent)
  if available(TRAIN,"describe_train") then u.button(f,"train",L("train")) end
  if available("ppd","get") and available("ppd","district") then u.button(f,"transformer",L("transformer")) end
  if plan.train or plan.transformer then u.button(f,"forget-links",L("forget-links")) end
  if plan.train then
    local value=train(c,plan.train)
    if not parent.valid or not c.player.valid then return end
    u.label(parent,value or L("no-train"),c.width)
  end
  if plan.transformer then
    local value=power(c,plan.transformer)
    if not parent.valid or not c.player.valid then return end
    u.label(parent,value or L("no-power"),c.width)
  end
end
function P.evaluate(routes,limit)
  for _,r in ipairs(routes) do
    r.longest,r.sum=0,0
    for _,length in ipairs(r.legs) do r.longest=math.max(r.longest,length); r.sum=r.sum+length end
    r.status=#r.legs==0 and "no-legs" or r.longest>limit and "over-limit" or "candidate"
  end
  for _,a in ipairs(routes) do
    if a.status=="candidate" then
      for _,b in ipairs(routes) do
        if b.status~="over-limit" and b.status~="no-legs" and b.trunk<=a.trunk and b.longest<=a.longest and b.sum<=a.sum
          and (b.trunk<a.trunk or b.longest<a.longest or b.sum<a.sum) then a.status="dominated"; break end
      end
    end
  end
  return routes
end
local function inputs(name,set,products)
  local proto=prototypes.entity[name]
  if not proto or proto.type~="resource" then return end
  local mine=proto.mineable_properties
  if mine.required_fluid then set[mine.required_fluid]=true end
  if products then
    for _,p in ipairs(mine.products or {}) do products[p.type..":"..p.name]={name=p.name,type=p.type} end
  end
end
local function observed(r)
  return (r.source=="area" or r.confirmed) and (report.observed(r,r.name) or report.observed(r,r.partner))
end
local function materials(r,c,fluids,future,products)
  for _,name in ipairs({r.name,r.partner}) do
    if report.observed(r,name) then inputs(name,fluids,products) end
    if future then
      local core=report.possible_core(c,r,name)
      if core and (r.seen[core] or report.observed(r,name)) then inputs(core,future) end
    end
  end
end
local function list(parent,c,key,values,products)
  local names=S.sorted(values)
  local parts={""}
  for i,name in ipairs(names) do
    local p=values[name]
    local proto
    if products then proto=p.type=="fluid" and prototypes.fluid[p.name] or prototypes.item[p.name]
    else proto=prototypes.fluid[name] end
    if i>1 then parts[#parts+1]=", " end
    parts[#parts+1]=proto and proto.localised_name or name
    if i==8 and #names>i then parts[#parts+1]="…"; break end
  end
  c.ui.label(parent,L(key,#names,#names>0 and parts or "—"),c.width)
end
local function compare(c,parent,plan,targets)
  local u=c.ui
  local origin=plan.anchor
  if not origin then u.label(parent,L("choose-origin"),c.width); return end
  local routes={}
  for i,stop in ipairs(plan.stops) do
    local legs={}
    for j,r in ipairs(targets) do legs[j]=distance(r,stop) end
    routes[i]={trunk=distance(origin,stop),legs=legs}
  end
  P.evaluate(routes,plan.limit or 220)
  for i,r in ipairs(routes) do
    local f=u.line(parent)
    local stop=plan.stops[i]
    local e=stop.entity
    local linked=own(c,e) and e.position.x==stop.x and e.position.y==stop.y
    u.button(f,"compare-from",L("compare-from",i),i)
    u.button(f,"remove-stop",L("discard"),i)
    u.label(f,L(linked and "existing-stop" or "draft-stop",report.gps(c.surface,stop)))
    if #targets>0 then
      local lengths={}
      for j,length in ipairs(r.legs) do lengths[#lengths+1]="#"..targets[j].id..": "..round(length) end
      u.label(parent,L("distances",round(r.trunk),table.concat(lengths," / "),round(r.longest),round(r.sum),L(r.status)),c.width)
    else u.label(parent,L("no-legs"),c.width) end
  end
  u.label(parent,L("route-help"),c.width)
end
local function suggestions(c,parent,source)
  local choices,known={},{}
  materials(source,c,known)
  for _,id in ipairs(c.book.ids) do
    local r=c.book.rows[id]
    if r~=source and not r.stale and not r.in_plan then
      local common=false
      local fluids={}
      materials(r,c,fluids)
      for name in pairs(fluids) do if known[name] then common=true; break end end
      choices[#choices+1]={row=r,rank=observed(r) and (common and 1 or 2) or 3,d=distance(r,source)}
    end
  end
  table.sort(choices,function(a,b)
    if a.rank~=b.rank then return a.rank<b.rank end
    if a.d~=b.d then return a.d<b.d end
    return a.row.id<b.row.id
  end)
  for i=1,math.min(#choices,4) do
    local s=choices[i]
    c.ui.button(parent,"branch-add",L("suggestion",s.row.id,report.label(s.row.name),round(s.d),L("match-"..s.rank)),s.row.id)
  end
end
function P.detail(c,parent,r,width)
  if r.in_plan then c.ui.label(parent,L("planned"),width) end
end
function P.draw(c,parent)
  local u,v,b=c.ui,c.view,c.book
  local plan=b.plan
  local source=b.rows[v.first]
  local f=u.line(parent)
  u.button(f,"anchor",L("anchor"))
  u.button(f,"station",L("station"),nil,#plan.stops<3)
  if source and not source.stale then
    u.button(f,"branch-add",L("branch-add",source.id),source.id,not source.in_plan and #plan.ids<6)
    u.button(f,"suggest",L("suggest"))
  end
  if v.suggestions and source then suggestions(c,parent,source) end
  if plan.anchor then u.label(parent,L("route-origin",report.gps(c.surface,plan.anchor)),c.width) end
  f=u.line(parent)
  u.label(f,L("max-leg"))
  f.add{type="textfield",name="maxleg",numeric=true,allow_negative=false,allow_decimal=false,text=tostring(plan.limit or 220)}.style.width=90
  u.button(f,"set-limit",L("apply-limit"))
  local targets,fluids,future,products={},{},{},{}
  for _,id in ipairs(plan.ids) do
    local r=b.rows[id]
    if r then
      local include=observed(r)
      if include then targets[#targets+1]=r; materials(r,c,fluids,future,products) end
      f=u.line(parent)
      u.button(f,"branch-remove",L("discard"),id)
      u.button(f,"shipment",L(plan.current==id and "shipping" or "shipment"),id,include and plan.current~=id)
      u.label(f,L(include and "in-route" or "prospect",id,report.label(r.name),report.status(r)),math.max(200,c.width-280))
      if r.nests then u.label(parent,L("nests",math.floor((game.tick-r.nests)/3600)),c.width) end
      if r.guard then u.label(parent,L("guard-forecast"),c.width) end
    end
  end
  if #plan.ids==0 then u.label(parent,L("choose-fields"),c.width) end
  compare(c,parent,plan,targets)
  list(parent,c,"liquid-list",fluids); list(parent,c,"product-list",products,true); list(parent,c,"late-list",future)
  u.label(parent,L("consist"),c.width)
  if fluids.steam then
    f=u.line(parent)
    u.button(f,"steam-local",L("steam-local"),nil,plan.steam~="local")
    u.button(f,"steam-deliver",L("steam-deliver"),nil,plan.steam~="deliver")
    if plan.steam then u.label(parent,L("prepare-"..plan.steam),c.width) end
  end
  local current=b.rows[plan.current]
  if current then
    f=u.line(parent); u.label(f,L("lead-time",current.id))
    f.add{type="textfield",name="lead",numeric=true,allow_negative=false,allow_decimal=false,text=tostring(plan.lead or 210)}.style.width=80
    u.button(f,"set-time",L("apply-limit"))
    u.button(f,"watch-site",L("readings"),current.id)
    local w=current.watch
    local backup=w and b.rows[w.backup]
    if backup and backup.reserve and not backup.stale and (backup.name==w.name or backup.partner==w.name) then
      u.label(parent,L(report.backup(backup,w.name),backup.id,report.label(w.name)),c.width)
    else u.label(parent,L("needs-backup"),c.width) end
    if w and not w.stale and w.minutes then
      u.label(parent,L(w.minutes<=(plan.lead or 210) and "switch" or "enough",round(w.minutes)),c.width)
    elseif w and w.state=="exhausted" then u.label(parent,L("exhausted"),c.width)
    else u.label(parent,L("insufficient"),c.width) end
  end
  readings(c,parent,plan)
end
local function entity_at(c,p,kind)
  if not S.visible(c.surface,c.player.force,{x=math.floor(p.x/32),y=math.floor(p.y/32)}) then return end
  local filter={position=p,force=c.player.force,limit=1}
  if kind=="transformer" then filter.name={"ppd-transformer-40","ppd-transformer-80","ppd-transformer-160","ppd-transformer-320"}
  else filter.type=kind=="train" and {"locomotive","cargo-wagon","fluid-wagon","artillery-wagon"} or "train-stop" end
  local e=c.surface.find_entities_filtered(filter)[1]
  if e and e.valid then
    local center=e.position
    if S.visible(c.surface,c.player.force,{x=math.floor(center.x/32),y=math.floor(center.y/32)}) then return e end
  end
end
function P.pick(c,request,e)
  local k=request.kind
  if k~="train" and k~="transformer" and k~="anchor" and k~="station" then return false end
  if request.revision~=c.book.revision then c.player.print(L("conflict")); return true end
  local plan=c.book.plan
  local p=e.cursor_position
  if k=="anchor" then plan.anchor={x=p.x,y=p.y}
  elseif k=="station" and #plan.stops<3 then
    local entity=entity_at(c,p,k)
    if own(c,entity) then p=entity.position end
    plan.stops[#plan.stops+1]={x=p.x,y=p.y,entity=entity}
  elseif k=="train" or k=="transformer" then
    local entity=entity_at(c,p,k)
    if not own(c,entity) then c.player.print(L("unavailable-object")); return true end
    if k=="train" then
      local t=entity.train
      if not t or not t.valid then c.player.print(L("no-train")); return true end
      plan.train={id=t.id,entity=entity}
    else plan.transformer=entity end
  end
  ledger.changed(c.book)
  return true
end
function P.handle(c,k,id,el)
  local v,b,u=c.view,c.book,c.ui
  local plan,r=b.plan,b.rows[id]
  if k=="suggest" then v.suggestions=not v.suggestions; return true
  elseif k=="anchor" or k=="station" or k=="transformer" or k=="train" then
    u.pick(c,k,L("pick-"..k)); return true
  elseif k=="branch-add" and r and not r.stale and not r.in_plan then
    if #plan.ids>=6 or not ledger.pin(b,r,true) then c.player.print(L("plan-full")); return true end
    plan.ids[#plan.ids+1]=id; r.in_plan=true
  elseif k=="branch-remove" and r then
    for i,n in ipairs(plan.ids) do if n==id then table.remove(plan.ids,i); break end end
    if plan.current==id then plan.current=nil end
    r.in_plan=nil
  elseif k=="compare-from" and plan.stops[id] then
    local t=plan.stops[id]; v.reference={x=t.x,y=t.y}; v.tab="cards"; v.reset_scroll=true; return true
  elseif k=="remove-stop" and plan.stops[id] then table.remove(plan.stops,id)
  elseif k=="set-limit" or k=="set-time" then
    local n=tonumber(el.parent[k=="set-time" and "lead" or "maxleg"].text)
    if not n or n%1~=0 or n<1 or n>3000000 then c.player.print(L("bad-limit")); return true end
    if k=="set-time" then plan.lead=n else plan.limit=n end
  elseif k=="shipment" and r and r.in_plan and observed(r) then plan.current=id
  elseif k=="steam-local" then plan.steam="local"
  elseif k=="steam-deliver" then plan.steam="deliver"
  elseif k=="forget-links" then plan.train=nil; plan.transformer=nil
  else return false end
  ledger.changed(b); return true
end
return P
