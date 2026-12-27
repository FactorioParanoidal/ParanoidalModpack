-- Instant, personal transects. They are never survey claims or automatic
-- measurements. Even in field mode a drill can hit a neighbouring deposit.
local S=require("runtime.samples")
local report=require("runtime.report")
local survey=require("survey")
local M={}
local floor,min,max=math.floor,math.min,math.max
local function L(k,...) return {"rso-log."..k,...} end
local function now(tick) return floor((game.tick-tick)/60) end
local function add_mark(v,obj)
  v.overlays=v.overlays or {}; v.overlays[#v.overlays+1]=obj
end
function M.close(v)
  for _,obj in ipairs(v.overlays or {}) do if obj.valid then obj.destroy() end end
  v.overlays=nil
end
local function mark_line(c,a,b,color)
  add_mark(c.view,rendering.draw_line{surface=c.surface,players={c.player.index},time_to_live=900,
    from=a,to=b,color=color,width=3})
end
local function part_keys(parts)
  local keys={}
  for _,p in ipairs(parts) do keys[S.key(p.x,p.y)]=true end
  return keys
end
local function relevant(info,row,r)
  return not row or (r.owner==row.owner and (r.name==row.name or r.name==row.partner
    or r.name==survey.core(info,row.name) or r.name==survey.core(info,row.partner)))
end
local bars={"▁","▂","▃","▄","▅","▆","▇","█"}
local function plot(n,missing,series,points)
  local maxval=1
  for _,v in pairs(series) do maxval=max(maxval,v) end
  local out={}
  for i=1,n do
    local amount=series[i] or 0
    out[i]=missing[i] and "?" or amount==0 and "·" or points and "◆" or bars[math.ceil(8*amount/maxval)]
  end
  return table.concat(out)
end
local function section(c,a,b,row)
  local line,parts,tiles,rev=S.line(a,b)
  if not line then c.player.print(L("shorter")); return end
  local result={a={x=line[1].x,y=line[1].y},b={x=line[#line].x,y=line[#line].y},
    owner=row and row.id,keys=part_keys(parts),tick=game.tick,count=#line,known=0,series={}}
  local hits={}
  for _,part in ipairs(parts) do
    local resources,err=S.read(c.surface,c.player.force,part)
    if resources then
      part.known=true
      for _,r in ipairs(resources) do
        local idx=tiles[S.key(floor(r.x),floor(r.y))]
        if idx then r.idx=idx; hits[#hits+1]=r end
      end
    elseif err=="dense" then result.dense=true end
  end
  if row and not S.owners(c.surface,c.info,hits) then c.player.print(L("unknown")); return end
  local missing,n={},math.ceil(#line/4)
  local traces={}
  if row then traces[row.name]={}; if row.partner then traces[row.partner]={} end end
  for _,p in ipairs(line) do
    if not p.part.known then missing[p.bin]=true else result.known=result.known+1 end
  end
  local seam,last={},nil
  for _,r in ipairs(hits) do
    if relevant(c.info,row,r) then
      local cell=line[r.idx]
      local fluid=prototypes.entity[r.name].mineable_properties.required_fluid
      if fluid then
        if cell.fluid and cell.fluid~=fluid then cell.mixed=true end
        cell.fluid=fluid
      end
      local series=traces[r.name] or {}; traces[r.name]=series
      local i=cell.bin
      series[i]=(series[i] or 0)+(S.finite(c.surface.index,r.name) and r.amount or 1)
    else result.foreign=true end
  end
  -- An unseen gap, a different field or an empty cell is not a boundary.
  -- Traverse in canonical order so reversing a line keeps the same markers.
  for i=1,#line do
    local p=line[rev and #line+1-i or i]
    if #seam<8 and (p.mixed or (last and p.fluid and last~=p.fluid)) then seam[#seam+1]={x=p.x,y=p.y} end
    last=nil
    if not p.mixed then last=p.fluid end
  end
  for _,name in ipairs(S.sorted(traces)) do
    local series=traces[name]
    local point=not S.finite(c.surface.index,name)
    local total=0
    for _,v in pairs(series) do total=total+v end
    result.series[#result.series+1]={name=name,plot=plot(n,missing,series,point),total=total,point=point}
  end
  result.seam=seam
  local v=c.view
  M.close(v)
  v.cut=result; v.trials=nil; v.tab="section"
  if #line>1 then mark_line(c,result.a,result.b,{0.4,0.84,1}) end
  for _,p in ipairs(seam) do mark_line(c,{p.x-0.8,p.y-0.8},{p.x+0.8,p.y+0.8},{1,0.5,0.18}) end
end

local function input(proto,fluid)
  for _,box in pairs(proto.fluidbox_prototypes or {}) do
    if (box.production_type=="input" or box.production_type=="input-output") and (not box.filter or box.filter.name==fluid) then return true end
  end
  return false
end
local function snap(x,width) return width%2==1 and floor(x)+0.5 or floor(x+0.5) end
local function footprint(c,p,installed)
  local v=c.view
  if installed then
    local part={x=floor(p.x/32),y=floor(p.y/32)}
    if not S.visible(c.surface,c.player.force,part) then return nil,"fog" end
    local e=c.surface.find_entities_filtered{type="mining-drill",force=c.player.force,position=p,limit=1}[1]
    if not (e and e.valid) then return nil,"select-drill" end
    local center=e.position
    if not S.visible(c.surface,c.player.force,{x=floor(center.x/32),y=floor(center.y/32)}) then return nil,"fog" end
    local box=e.mining_area
    if not box then return nil,"geometry" end
    return {name=e.name,quality=e.quality.name,x=e.position.x,y=e.position.y,installed=true,
      area={x1=box.left_top.x,y1=box.left_top.y,x2=box.right_bottom.x,y2=box.right_bottom.y}}
  end
  local proto=v.drill and prototypes.entity[v.drill]
  local quality=v.quality and prototypes.quality[v.quality]
  if not (proto and proto.type=="mining-drill" and quality and c.player.force.is_quality_unlocked(quality.name)
      and proto.tile_width==proto.tile_height and proto.build_grid_size==1 and not proto.has_flag("placeable-off-grid")) then
    return nil,"geometry"
  end
  local r=proto.get_mining_drill_radius(quality.name)
  if not r or r<=0 then return nil,"geometry" end
  local x,y=snap(p.x,proto.tile_width),snap(p.y,proto.tile_height)
  -- Where a theoretical boundary traverses a tile centre we cannot assert a
  -- unique active area. Use a built drill for such modded footprints.
  if (x-r)%1==0.5 or (y-r)%1==0.5 then return nil,"geometry" end
  return {name=proto.name,quality=quality.name,x=x,y=y,area={x1=x-r,x2=x+r,y1=y-r,y2=y+r}}
end
local function trial(c,p,installed)
  local test,err=footprint(c,p,installed)
  if not test then c.player.print(L(err)); return end
  local parts=S.parts(test.area,16)
  if not parts then c.player.print(L("geometry")); return end
  local proto=prototypes.entity[test.name]
  local categories=proto.resource_categories or {}
  local names,fluids,products={},{},{}
  test.tick=game.tick; test.keys=part_keys(parts)
  for _,part in ipairs(parts) do
    local rows,problem=S.read(c.surface,c.player.force,part)
    if not rows then test.problem=problem; break end
    for _,r in ipairs(rows) do
      local ore=prototypes.entity[r.name]
      if categories[ore.resource_category] then
        local mine=ore.mineable_properties
        names[r.name]=true
        if mine.required_fluid then fluids[mine.required_fluid]=true end
        for _,prod in ipairs(mine.products or {}) do products[prod.type..":"..prod.name]=true end
      else test.wrong=true end
    end
  end
  test.names=S.sorted(names); test.fluids=S.sorted(fluids)
  local count=#S.sorted(products)
  if test.problem then test.names={}; test.fluids={}; test.wrong=nil
  else
    test.sort=count>1
    test.mixed=#test.fluids>1
    for _,fluid in ipairs(test.fluids) do
      if not c.player.force.mining_with_fluid then test.locked=true end
      if not input(proto,fluid) then test.no_input=true end
    end
    if not next(names) then test.problem=test.wrong and "category" or "bare"
    elseif count==0 then test.problem="unknown" end
  end
  local v=c.view
  v.trials=v.trials or {}
  if #v.trials>=3 then c.player.print(L("trial-full")); return end
  v.trials[#v.trials+1]=test
  add_mark(v,rendering.draw_rectangle{surface=c.surface,players={c.player.index},time_to_live=900,
    left_top={test.area.x1,test.area.y1}, right_bottom={test.area.x2,test.area.y2},filled=false,
    width=3,color=(test.problem or test.mixed or test.wrong or test.locked or test.no_input) and {1,0.53,0.2} or {0.41,0.78,1}})
end
local function chooser(c,parent)
  local v=c.view
  local drills={}
  for name,p in pairs(prototypes.get_entity_filtered{{filter="type",type="mining-drill"}}) do
    if not p.hidden and p.items_to_place_this and #p.items_to_place_this>0 then drills[#drills+1]=name end
  end
  table.sort(drills)
  local qualities={}
  for name,p in pairs(prototypes.quality) do
    if not p.hidden and c.player.force.is_quality_unlocked(name) then qualities[#qualities+1]=name end
  end
  table.sort(qualities,function(a,b)
    local pa,pb=prototypes.quality[a],prototypes.quality[b]
    if pa.level~=pb.level then return pa.level<pb.level end
    return a<b
  end)
  local function dropdown(f,key,values,group,default)
    if #values==0 then v[key]=nil; return end
    local items,idx={},1
    for i,name in ipairs(values) do
      items[i]=group[name].localised_name
      if name==(v[key] or default) then idx=i end
    end
    v[key]=values[idx]
    f.add{type="drop-down",items=items,selected_index=idx,tags={rso="choose-"..key,values=values}}.style.maximal_width=265
  end
  local f=c.ui.line(parent)
  dropdown(f,"drill",drills,prototypes.entity,"electric-mining-drill")
  dropdown(f,"quality",qualities,prototypes.quality,"normal")
end
function M.draw(c,parent)
  local u,v=c.ui,c.view
  local row=c.book.rows[v.first]
  local f=u.line(parent)
  u.button(f,"cut",L("cut-all"))
  if row and row.owner and not row.stale then u.button(f,"cut-site",L("cut-one",row.id),row.id) end
  u.label(parent,L("cut-help"),c.width)
  local cut=v.cut
  if cut then
    u.label(parent,L("crossing",report.gps(c.surface,cut.a),report.gps(c.surface,cut.b),cut.known,cut.count,now(cut.tick)),c.width)
    u.label(parent,cut.owner and L("cut-one",cut.owner) or L("cut-all"),c.width)
    if cut.stale then u.label(parent,L("stale"),c.width)
    else
      if cut.dense then u.label(parent,L("dense"),c.width) end
      if cut.foreign then u.label(parent,L("foreign"),c.width) end
      if #cut.series==0 then u.label(parent,L("no-observations"),c.width) end
      for _,s in ipairs(cut.series) do
        u.label(parent,L(s.point and "cut-points" or "cut-stock",report.label(s.name),s.plot,s.total,report.supply(s.name)),c.width)
      end
      if #cut.seam>0 then u.label(parent,L("seam",report.gps(c.surface,cut.seam[1])),c.width) end
    end
  end
  u.label(parent,L("try-drills"),c.width).style.font="default-bold"
  chooser(c,parent)
  local n=#(v.trials or {})
  f=u.line(parent)
  u.button(f,"try",L("try"),nil,n<3 and v.drill~=nil and v.quality~=nil)
  u.button(f,"installed",L("installed"),nil,n<3)
  u.button(f,"forget-trials",L("forget-trials"),nil,n>0)
  for i,test in ipairs(v.trials or {}) do
    local q=prototypes.quality[test.quality]
    u.label(parent,L("trial",i,report.label(test.name),q and q.localised_name or L("unknown"),report.gps(c.surface,test),now(test.tick)),c.width)
    if test.stale or test.problem then u.label(parent,L(test.stale and "stale" or test.problem),c.width)
    else
      for _,name in ipairs(test.names) do u.label(parent,L("output",report.label(name),report.supply(name)),c.width) end
      u.label(parent,L(test.sort and "sort" or "single-product"),c.width)
      if test.mixed then u.label(parent,L("mixed"),c.width) end
      if test.wrong then u.label(parent,L("category"),c.width) end
      if test.locked then u.label(parent,L("locked"),c.width) end
      if test.no_input then u.label(parent,L("no-input"),c.width) end
    end
  end
  u.label(parent,L("trial-caution"),c.width)
  if script.active_mods["mining-patch-planner"] then
    u.label(parent,L("planner"),c.width)
    if cut and not cut.stale and cut.seam[1] then u.button(parent,"handoff",L("handoff")) end
  end
end
function M.handle(c,k,id,el)
  local v=c.view
  if k=="cut" or k=="cut-site" then c.ui.pick(c,k,L("drag"),id)
  elseif k=="try" or k=="installed" then c.ui.pick(c,k,L(k=="try" and "click" or "select-drill"))
  elseif k=="forget-trials" then v.trials=nil; M.close(v)
  elseif k=="handoff" and script.active_mods["mining-patch-planner"] and v.cut and not v.cut.stale and v.cut.seam[1] then
    -- Keep only a text reference in the player's chat. Never take the
    -- planner's tool, dispatch a synthetic selection or start a layout.
    c.player.print(L("planner-note",report.gps(c.surface,v.cut.seam[1]),now(v.cut.tick),L("planner")))
    c.ui.close(c.player); c.dismiss=true
  elseif k=="choose-drill" or k=="choose-quality" then v[k:sub(8)]=el.tags.values[el.selected_index]
  elseif k=="archive-cut" then
    local a=c.book.archives and c.book.archives[id]
    if a then
      local t=(a.direction-1)*math.pi/4
      local dx,dy=math.floor(30*math.cos(t)+0.5),math.floor(30*math.sin(t)+0.5)
      section(c,{x=a.x-dx,y=a.y-dy},{x=a.x+dx,y=a.y+dy})
    end
  else return false end
  return true
end
function M.pick(c,request,e)
  local k=request.kind
  if k=="cut" or k=="cut-site" then
    local row=request.id and c.book.rows[request.id]
    if k=="cut-site" and not (row and row.owner and not row.stale) then c.player.print(L("conflict")); return true end
    section(c,e.position,e.cursor_position,row)
  elseif k=="try" or k=="installed" then trial(c,e.cursor_position,k=="installed")
  else return false end
  return true
end
function M.invalidate(si,keys)
  for _,v in pairs(storage.rso_views or {}) do
    if v.surface==si then
      local function dirty(r)
        if not r then return end
        for k in pairs(r.keys) do if not keys or keys[k] then r.stale=true; M.close(v); break end end
      end
      dirty(v.cut)
      for _,test in ipairs(v.trials or {}) do dirty(test) end
    end
  end
end
return M
