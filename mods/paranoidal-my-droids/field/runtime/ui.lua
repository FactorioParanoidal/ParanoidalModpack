local C = require("field.shared")
local U = require("field.runtime.common")
local R = require("field.runtime.registry")
local Job = require("field.runtime.jobs")
local S = require("field.runtime.stock")
local Grove = require("field.runtime.grove")
local Assay = require("field.runtime.field")
local Menu = require("menu-names")
local modes = {"wood","specimen","nursery"}
local M = {}
local L = U.label
local root_name = "my-droids-field"
local names = {repair="SEAM ШОВ Шов шов",courier="LOT ЛОТ Лот лот",scout="DEW РОСА Роса роса",
               lab="ASSAY ПРОБА Проба проба",power="RESERVE РЕЗЕРВ Резерв резерв"}
local port_names = {C.role.courier.port,C.role.lab.port}

local function child(p,kind,name,caption,style)
  return p.add{type=kind,name=name,caption=caption,style=style}
end
local function dropdown(p,name,items,index)
  local e=p.add{type="drop-down",name=name,items=items,selected_index=index or 1}
  e.style.horizontally_stretchable=true
  e.style.minimal_width=64
  return e
end
local function label(p,name,caption,style)
  local e=child(p,"label",name,caption,style)
  e.style.single_line=false
  return e
end
local function button(p,name,key)
  return child(p,"button",name,L(key or name))
end
local function line(p,name)
  return p.add{type="flow",name=name,direction="horizontal"}
end
local function point_name(e)
  return string.format("%.1f, %.1f",e.position.x,e.position.y)
end
local function coordinates(p)
  return string.format("%.1f, %.1f",p.x,p.y)
end

local function counts(p,role)
  local docks, returns = p.force.get_entity_count(C.role[role].dock), 0
  local force=p.force_index
  for _,r in pairs(R.state().slots) do
    if r.force==force and r.role==role and r.phase=="recovery" then returns=returns+1 end
  end
  return docks,returns
end

-- Captions and drop-down items are nested LocalisedString arrays, not comparable by table identity.
local function equal(a,b)
  if a==b then return true end
  if type(a)~="table" or type(b)~="table" or #a~=#b then return false end
  for i=1,#a do if not equal(a[i],b[i]) then return false end end
  return true
end
local function caption(v,e,value)
  local k=e.name
  if not equal(v.captions[k],value) then v.captions[k]=value; e.caption=value end
end
local function prop(e,k,value) if e[k]~=value then e[k]=value end end

local function populate(v,p,prefer)
  v.captions=v.captions or {}
  local entries, captions = {}, {L("pick")}
  local docks,returns=counts(p,v.role)
  if not v.tab then v.tab=docks==0 and returns>0 and "recovery" or "stations" end
  if returns==0 then v.tab="stations" end
  local nav=v.root.nav
  prop(nav,"visible",returns>0)
  prop(nav.stations,"toggled",v.tab=="stations")
  prop(nav.returns,"toggled",v.tab=="recovery")
  prop(v.root.filters,"visible",docks>0 or returns>0)
  local only_here=v.root.filters.here.state
  local filter=v.root.filters.search.text:lower():gsub("^#", "")
  local function matches(name)
    return filter=="" or name:lower():find(filter,1,true)~=nil
  end
  local function add(r,e)
    local role=r and r.role or C.station[e.name]
    local surface=(r and not r.surface_deleted and game.get_surface(r.surface)) or (not r and e.surface) or nil
    local site=surface and surface.name or "—"
    if only_here and surface~=p.physical_surface then return end
    local id=r and "#"..r.id or "—"
    local pos=e and point_name(e) or coordinates(r.last_pos)
    if not matches(id.." "..names[role].." "..role.." "..site.." "..pos) then return end
    entries[#entries+1]={id=r and r.id, dock=e, key=r and "r"..r.id or "d"..e.unit_number}
    local name=L("role-"..role)
    if r and r.phase~="recovery" then name=L("entry-status",name,L("phase-"..r.phase)) end
    captions[#captions+1]=L(r and r.phase=="recovery" and "entry-recovery" or "entry",name,id,site,pos)
  end
  local state=R.state()
  for i=1,C.slots do
    local r=state.slots[i]
    if r and r.force==p.force.index and r.role==v.role and ((v.tab=="recovery")== (r.phase=="recovery")) then
      add(r,U.valid(r.dock) and r.dock or nil)
    end
  end
  local note=L(v.tab=="recovery" and "recovery-guide" or "list-guide")
  if v.tab~="recovery" and docks>0 then
    local d=C.role[v.role]
    local selected=U.near(p,p.selected) and p.selected or nil
    local body=selected and state.by_id[state.bodies[selected.unit_number]]
    if body and body.role==v.role and not prefer then prefer="r"..body.id end
    if selected and selected.name==d.dock then
      local r=R.find(selected)
      if not prefer then prefer=r and "r"..r.id or "d"..selected.unit_number end
      if not r then add(nil,selected) end
    end
    local near=p.physical_surface.find_entities_filtered{name=d.dock,force=p.force,position=p.physical_position,radius=30,limit=33}
    table.sort(near,function(a,b) return a.unit_number<b.unit_number end)
    for i=1,math.min(32,#near) do
      local e=near[i]
      if e~=selected and not R.find(e) then add(nil,e) end
    end
    if #near>32 then note=L("list-limited") end
  end
  local index=1
  for i,entry in ipairs(entries) do if entry.key==prefer then index=i+1;break end end
  if index==1 and #entries>0 then index=2 end
  v.entries=entries
  if not equal(captions,v.station_items) then v.station_items=captions; v.root.station.items=captions end
  prop(v.root.station,"selected_index",index)
  prop(v.root.station,"visible",#entries>0)
  prop(v.root.guide,"visible",#entries>0)
  caption(v,v.root.guide,note)
end

local function selection(v,p)
  local entry=v.entries[v.root.station.selected_index-1]
  if not entry then return end
  if entry.id then
    local r=R.state().by_id[entry.id]
    if r and r.force==p.force.index and r.role==v.role and ((v.tab=="recovery")== (r.phase=="recovery")) then
      return r,r.dock,entry.key
    end
  elseif U.valid(entry.dock) and entry.dock.force==p.force and C.station[entry.dock.name]==v.role then
    return R.find(entry.dock),entry.dock,entry.key
  end
end

local function qname(q)
  return prototypes.quality[q] and prototypes.quality[q].localised_name or q
end

-- Cache only prototype ordering. A saved view owns its grade-to-index mapping.
local grades
local function quality_options(v,selected)
  if not grades then
    grades={}
    for name,proto in pairs(prototypes.quality) do
      grades[#grades+1]={name=name,level=proto.level,order=proto.order,caption=proto.localised_name}
    end
    table.sort(grades,function(a,b)
      if a.level~=b.level then return a.level<b.level end
      if a.order~=b.order then return a.order<b.order end -- defects share level zero
      return a.name<b.name
    end)
  end
  local items,index={L("any-quality")},1
  for i,grade in ipairs(grades) do
    v.qualities[i],items[i+1]=grade.name,grade.caption
    if grade.name==selected then index=i+1 end
  end
  return items,index
end

local function endpoints(v,p,r)
  local list,captions={},{L("pick-port")}
  local def,origin=C.role[r.role],r.dock.position
  local stops=r.role=="courier" and S.destinations or def.port
  local found=r.dock.surface.find_entities_filtered{name=stops,force=r.dock.force,position=origin,radius=def.max,limit=25}
  local eligible,pointed={},p.selected
  local function add(e)
    local position=e.position
    if U.radius(r.role,origin,position) then
      eligible[#eligible+1]={entity=e,dist=U.dist(origin,position),unit=e.unit_number,caption=coordinates(position)}
    end
  end
  -- A crowded inner dead zone can fill the native result limit before the intended port.
  if U.scope(r,pointed) and (pointed.name==def.port or r.role=="courier" and S.supply[pointed.name]) then add(pointed) end
  for _,e in ipairs(found) do if e~=pointed then add(e) end end
  table.sort(eligible,function(a,b)
    if a.entity==pointed or b.entity==pointed then return a.entity==pointed and b.entity~=pointed end
    return a.dist<b.dist or a.dist==b.dist and a.unit<b.unit
  end)
  local selection_index=1
  local assigned=R.state().assigned
  for i=1,math.min(24,#eligible) do
    local row=eligible[i]
    list[i]=row.entity
    local owner=assigned[row.unit]
    if r.role=="courier" and S.supply[row.entity.name] then
      captions[i+1]=L("supply-stop",row.entity.localised_name,row.caption)
    else
      captions[i+1]=L(owner and "port-assigned" or "port-available",row.caption,owner or "")
    end
    if row.entity==pointed then selection_index=i+1 end
  end
  v.options=list
  dropdown(v.root.body.config,"endpoint",captions,selection_index)
  if #found==25 then label(v.root.body.config,"endpoint-note",L("ports-limited")) end
end

local function refresh_return_ports(v,p,r,endpoint)
  local tick=game.tick
  local pointed=p.selected
  if tick<(v.return_refresh or 0) and v.return_selected==pointed then return end
  v.return_refresh,v.return_selected=tick+60,pointed
  local list,positions,seen={},{},{}
  local surface=p.physical_surface
  if p.character and p.character.valid and p.controller_type==defines.controllers.character
      and (r.surface_deleted or surface.index==r.surface) then
    local function add(e)
      if U.valid(e) and not seen[e.unit_number] and U.near(p,e) and S.chest(e) then
        local i=#list+1
        list[i],positions[i],seen[e.unit_number]=e,point_name(e),true
      end
    end
    add(pointed)
    for _,nameset in ipairs({C.docks,port_names}) do
      local found=surface.find_entities_filtered{name=nameset,force=p.force,position=p.physical_position,radius=30,limit=32}
      table.sort(found,function(a,b) return a.unit_number<b.unit_number end)
      for _,e in ipairs(found) do add(e) end
    end
  end
  local old=v.options
  local previous=old[endpoint.selected_index-1]
  local same=v.return_positions~=nil and #list==#old
  local index=#list==1 and 2 or 1
  for i,e in ipairs(list) do
    if e==previous then index=i+1 end
    if same and (e~=old[i] or positions[i]~=v.return_positions[i]) then same=false end
  end
  if same then return end
  local captions={L("pick-port")}
  for i,e in ipairs(list) do captions[i+1]=L("return-port",e.localised_name,positions[i]) end
  v.options,v.return_positions=list,positions
  endpoint.items=captions
  endpoint.selected_index=index
end

local function numbered_buttons(box,key,extra)
  button(box,key.."1")
  if extra then button(box,key.."2") end
end

local function configure(v,p,r,dock)
  local config=v.root.body.config
  config.clear()
  v.options,v.qualities={},{ }
  v.return_refresh,v.return_selected,v.return_positions=nil,nil,nil
  if not r then return end
  if r.phase=="recovery" then
    dropdown(config,"endpoint",{L("pick-port")})
    return
  end
  if not U.valid(dock) then return end
  local role=r.role
  if role=="repair" then
    dropdown(config,"distance",{L("radius",8),L("radius",16)},r.range==16 and 2 or 1)
    button(config,"apply")
  elseif role=="scout" then
    local marks=R.state().markers
    local mark=marks and marks[p.index]
    local draft=mark and mark.id==r.id and mark.surface==dock.surface and mark.force==p.force
    local point=draft and mark.point or r.point or {}
    local row=line(config,"point")
    for _,key in ipairs({"x","y"}) do
      label(row,"axis"..key,key:upper())
      local e=row.add{type="textfield",name=key,text=point[key] and tostring(point[key]) or "",numeric=true,allow_negative=true,allow_decimal=true}
      e.style.width=72
    end
    local here=button(config,"my-position")
    here.tooltip=L("remember-hint")
    button(config,"apply")
    if draft then label(config,"draft",L("remembered")) end
    if Grove.planting then label(config,"grove-help",L("grove-guide")) end
  else
    endpoints(v,p,r)
    numbered_buttons(line(config,"bind"),"bind",role=="lab")
    numbered_buttons(line(config,"unbind"),"unbind",role=="lab")
    if role=="courier" then
      label(config,"feed-guide",L("feed-guide"))
      local row=line(config,"cargo")
      label(row,"item-caption",L("item"))
      row.add{type="choose-elem-button",name="item",elem_type="item",item=r.item}
      dropdown(row,"grade",quality_options(v,r.filter_quality))
      button(config,"apply")
    elseif role=="lab" then
      if Grove.nursery then
        label(config,"nursery-help",L("nursery-guide"))
        if Assay.standard_seedlings then label(config,"grade-help",L("why-nursery-grade")) end
      end
      for i=1,2 do
        local port=r.ports[i]
        if port then
          local row=line(config,"table"..i)
          local choices={L("mode-wood"),L("mode-specimen")}
          if Grove.nursery or port.mode=="nursery" then choices[3]=L("mode-nursery") end
          dropdown(row,"mode",choices,port.mode=="nursery" and 3 or port.mode=="specimen" and 2 or 1)
          button(row,"mode"..i)
        end
      end
    end
  end
end

local function inventory_status(r)
  local t={""}
  for i=1,C.escrow_size do
    local s=r.stock[i]
    if s.valid_for_read then
      t[#t+1]=(#t==1 and "" or "; ")
      t[#t+1]=L("stock-entry",s.count,s.prototype.localised_name,qname(s.quality.name),
        s.is_repair_tool and L("durability",string.format("%.1f",s.durability)) or "")
    end
  end
  return #t>1 and t or L("empty")
end

local function set_action(e,enabled,v,retag)
  prop(e,"enabled",not not enabled)
  if retag then e.tags={ns=root_name,action=e.name,id=v.tag_id,rev=v.tag_rev,unit=v.tag_unit} end
end

local function assign_actions(element,enabled,v,retag)
  for _,e in ipairs(element.children) do
    if e.type=="button" then set_action(e,enabled,v,retag)
    elseif e.type=="flow" then assign_actions(e,enabled,v,retag) end
  end
end

local function fit(v)
  local box,max=v.root.body,v.width-28
  box.brief.directive.style.maximal_width=max-74
  for _,container in ipairs{v.root,box,box.config} do
    for _,e in ipairs(container.children) do
      if e.type=="label" or e.type=="drop-down" then e.style.maximal_width=max end
    end
  end
  local c=box.config
  if c.cargo then c.cargo.grade.style.maximal_width=max-118 end
  for i=1,2 do
    local row=c["table"..i]
    if row then row.mode.style.maximal_width=max-100 end
  end
end

local function result(r)
  local why,n=r.outcome,r.amount
  if why=="charge-delivered" or why=="boosted" then return L("result-kj",L("why-"..why),string.format("%.1f",n/1000)) end
  if r.role=="repair" then return L("result-hp",L("why-"..why),string.format("%.1f",n)) end
  if r.role=="scout" and why~="sample-delivered" then return L("result-grove",L("why-"..why),n) end
  return L("result",L("why-"..why),string.format("%.0f",n))
end

local function available(r)
  return r and r.phase=="home" and not r.input_pending and U.valid(r.stock) and r.stock.is_empty()
end

local function local_survey(p,r)
  return U.scope(r,r.dock) and p.physical_surface==r.dock.surface and
    p.controller_type==defines.controllers.character and U.valid(p.character)
end

local function add_route_part(route,part)
  if #route>1 then route[#route+1]=" · " end
  route[#route+1]=part
end

local function paint(v,p,rebuild)
  local root=v.root
  local r,dock,key=selection(v,p)
  local box=root.body
  local role=r and r.role or U.valid(dock) and C.station[dock.name]
  local recover=r and r.phase=="recovery"
  local config_rev=r and r.config_rev
  local reset=rebuild or v.key~=key or v.config_rev~=config_rev or not v.captions
  v.captions=v.captions or {}
  if reset then
    v.key,v.config_rev=key,config_rev
    root.note.caption=""
    configure(v,p,r,dock)
    box.actions.proof.state=false
    fit(v)
  end
  caption(v,box.brief.directive,L("directive-"..v.role))
  caption(v,box.hint,not role and (v.tab=="recovery" and L("no-recovery") or
    {"my-droids.field-build", "[item="..C.role[v.role].dock.."]", {"entity-name."..C.role[v.role].dock}}) or "")
  prop(box.hint,"visible",not role)
  prop(box.phase,"visible",not not role)
  caption(v,box.phase,r and L("phase-"..r.phase) or role and L("phase-uncommissioned") or "")
  local ok=r and U.valid(r.stock)
  prop(box.energy,"visible",r and not recover or false)
  local energy=r and r.energy or 0
  if v.energy~=energy then v.energy=energy; box.energy.value=energy/C.traction end
  caption(v,box.meter,r and not recover and L("meter",string.format("%.0f",energy/1000),qname(r.quality),
    r.role=="power" and L("freight",string.format("%.0f",r.freight/1000)) or "") or "")
  caption(v,box.stock,ok and L("stock",inventory_status(r)) or "")
  local tech=role and p.force.technologies[C.role[role].tech]
  local researched=tech and tech.researched
  local why=r and r.reason or role and (researched and "need-chassis" or "research")
  local stalled=r and r.phase=="stranded"
  local incoming=stalled and R.state().claims[r.body_unit]
  if incoming then why="rescue-incoming" end
  if not r and researched and S.index(S.chest(dock),S.plain,C.chassis) then why="ready" end
  caption(v,box.reason,why and L("why-"..why) or "")
  local dock_near=U.near(p,dock)
  local body_near=r and U.near(p,r.body)
  local attend=dock_near or stalled and body_near
  local at_home=available(r)
  local survey=role=="scout" and at_home
  local bookmark=survey and local_survey(p,r)
  local access=bookmark and "scout-away" or survey and "why-scout-local" or "near-dock"
  caption(v,box.access,role and not recover and not attend and L(access) or "")
  local route={""}
  if r and not recover then
    for i=1,2 do
      local port=r.ports[i]
      if port and U.valid(port.entity) then
        add_route_part(route,L("route",i,point_name(port.entity),r.role=="lab" and L("mode-"..port.mode) or port.entity.localised_name))
      end
    end
    if stalled and U.valid(r.body) then add_route_part(route,L("body-at",point_name(r.body))) end
    if r.item and prototypes.item[r.item] then
      add_route_part(route,L("filter",prototypes.item[r.item].localised_name,r.filter_quality and qname(r.filter_quality) or L("any-quality")))
    end
    if r.point then add_route_part(route,L("survey-point",coordinates(r.point))) end
    if r.last_sample then add_route_part(route,L("last-sample",coordinates(r.last_sample))) end
    if r.outcome and r.amount and r.amount>0 then add_route_part(route,result(r)) end
  end
  caption(v,box.route,route)
  local id,rev,unit=r and r.id,r and r.rev,U.valid(dock) and dock.unit_number or nil
  local retag=reset or v.tag_id~=id or v.tag_rev~=rev or v.tag_unit~=unit
  v.tag_id,v.tag_rev,v.tag_unit=id,rev,unit
  local config=not not (dock_near and at_home)
  if retag or v.config_enabled~=config then v.config_enabled=config; assign_actions(box.config,config,v,retag) end
  if role=="scout" and r and not recover and box.config["my-position"] then
    set_action(box.config["my-position"],bookmark,v,retag)
  end
  local a=box.actions
  prop(a.enroll,"visible",role and not r or false)
  set_action(a.enroll,dock_near and researched,v,retag)
  local idle=r and r.phase=="home" and not r.enabled or false
  prop(a.start,"visible",idle)
  caption(v,a.start,L(role=="scout" and "sample" or role=="power" and r and not r.ports[1] and "standby" or "start"))
  set_action(a.start,config and researched,v,retag)
  prop(a.plant,"visible",idle and role=="scout" and Grove.planting or false)
  set_action(a.plant,config and researched,v,retag)
  prop(a.pause,"visible",r and r.enabled and not recover or false)
  set_action(a.pause,dock_near,v,retag)
  prop(a.recall,"visible",r and not recover and r.phase~="home" or false)
  set_action(a.recall,attend and not incoming and energy>C.epsilon,v,retag)
  prop(a.rescue,"visible",stalled and energy<C.reserve-C.epsilon or false)
  set_action(a.rescue,attend and not incoming,v,retag)
  local can_retire=r and not recover and (r.phase=="home" or r.phase=="stranded") or false
  if not can_retire or v.retire_phase~=r.phase then
    if a.proof.state then a.proof.state=false end
    v.retire_phase=can_retire and r.phase or nil
  end
  prop(a.proof,"visible",can_retire)
  prop(a.retire,"visible",can_retire and a.proof.state)
  set_action(a.retire,body_near and can_retire,v,retag)
  prop(a.recover,"visible",not not recover)
  local endpoint=recover and box.config.endpoint
  if endpoint then refresh_return_ports(v,p,r,endpoint) end
  local dest=endpoint and v.options[endpoint.selected_index-1]
  set_action(a.recover,endpoint and U.near(p,dest),v,retag)
end

function M.detach(index)
  R.state().views[index]=nil
end

function M.mount(p,parent,role,height,width,focus,tab)
  -- The filter, guide and feedback can wrap too. Keep one scroll boundary
  -- below the permanent menu heading/role picker, including on small screens.
  local root=parent.add{type="scroll-pane",name=root_name,vertical_scroll_policy="auto",horizontal_scroll_policy="never"}
  root.style.horizontally_stretchable=true
  root.style.maximal_height=height+90
  root.style.maximal_width=width
  local nav=line(root,"nav")
  button(nav,"stations");button(nav,"returns")
  local filters=line(root,"filters")
  local search=filters.add{type="textfield",name="search",text="",tooltip=L("search-hint")}
  search.style.horizontally_stretchable=true
  search.style.minimal_width=48
  button(filters,"refresh","search")
  filters.add{type="checkbox",name="here",state=false,caption=L("here")}
  dropdown(root,"station",{L("pick")})
  label(root,"guide","")
  local box=root.add{type="flow",name="body",direction="vertical"}
  box.style.horizontally_stretchable=true
  local brief=line(box,"brief")
  brief.style.vertical_align="center"
  brief.add{type="sprite",sprite="technology/"..C.role[role].tech,resize_to_sprite=false}.style.size=64
  label(brief,"directive", "", "caption_label")
  label(box,"hint", "")
  label(box,"phase", "", "bold_label")
  local energy=child(box,"progressbar","energy")
  energy.style.horizontally_stretchable=true
  label(box,"meter", "")
  label(box,"stock", "")
  label(box,"route", "")
  label(box,"reason", "", "bold_label")
  label(box,"access", "")
  box.add{type="flow",name="config",direction="vertical"}
  local a=box.add{type="flow",name="actions",direction="vertical"}
  for _,name in ipairs({"enroll","start","plant","pause","recall","rescue","recover"}) do
    local primary=name=="enroll" or name=="start" or name=="rescue" or name=="recover"
    child(a,"button",name,L(name),primary and "green_button" or nil)
  end
  a.plant.tooltip=L("grove-guide")
  a.rescue.tooltip=L("rescue-hint")
  a.add{type="checkbox",name="proof",state=false,caption=L("retire-confirm"),tooltip=L("why-near-body")}
  child(a,"button","retire",L("retire"),"red_button").tooltip=L("why-near-body")
  label(root,"note", "")
  local v={root=root,role=role,entries={},options={},width=width,tab=tab}
  R.state().views[p.index]=v
  populate(v,p,focus)
  paint(v,p,true)
  return root
end

function M.resize(index,height,width)
  local v=R.state().views[index]
  if v and U.valid(v.root) then
    v.root.style.maximal_height=height+90
    v.root.style.maximal_width=width
    v.width=width
    fit(v)
  end
end

local function inside(element,root)
  while U.valid(element) do
    if element==root then return true end
    element=element.parent
  end
  return false
end

local function attached(index,v)
  local window=storage.droid_menu[index]
  return window and window.layout==Menu.layout and window.role==v.role and window.panel==v.root and U.valid(v.root)
end

local function context(event)
  local index=event.player_index
  local v=R.state().views[index]
  if not (v and attached(index,v) and U.valid(event.element) and inside(event.element,v.root)) then return end
  local p=game.get_player(index)
  if p then return v,p end
end

local function refresh(v,p,key)
  populate(v,p,key or v.key)
  paint(v,p,true)
end

function M.selection(event)
  local v,p=context(event)
  if not v then return end
  if event.element==v.root.station then paint(v,p,true)
  elseif v.tab=="recovery" and event.element==v.root.body.config.endpoint then paint(v,p,false) end
end

function M.confirm(event)
  local v,p=context(event)
  if v and event.element==v.root.filters.search then refresh(v,p) end
end

function M.checked(event)
  local v,p=context(event)
  if not v then return end
  if event.element==v.root.filters.here then refresh(v,p)
  elseif event.element==v.root.body.actions.proof then paint(v,p,false) end
end

local function change(v,p,r,action)
  local config=v.root.body.config
  if action=="start" or action=="plant" then return Job.start(r,action=="plant") end
  if action=="rescue" then return Job.rescue(r,game.tick) end
  if action=="pause" then return Job.pause(r) end
  if action=="recall" then return Job.recall(r,game.tick) end
  if action=="apply" then
    if r.role=="repair" then return Job.configure(r,{range=config.distance.selected_index==2 and 16 or 8}) end
    if r.role=="courier" then return Job.configure(r,{item=config.cargo.item.elem_value,quality=v.qualities[config.cargo.grade.selected_index-1]}) end
    if r.role=="scout" then
      local ok,why=Job.configure(r,{x=tonumber(config.point.x.text),y=tonumber(config.point.y.text)})
      local marks=R.state().markers
      if ok and marks and marks[p.index] and marks[p.index].id==r.id then marks[p.index]=nil end
      return ok,why
    end
  end
  local bind=action:match("^bind([12])$")
  if bind then
    local entity=v.options[config.endpoint.selected_index-1]
    if not U.valid(entity) then return false,"pick-port" end
    return R.bind(r,tonumber(bind),entity)
  end
  local unbind=action:match("^unbind([12])$")
  if unbind then return R.bind(r,tonumber(unbind),nil) end
  local mode=action:match("^mode([12])$")
  if mode then return Job.configure(r,{slot=tonumber(mode),mode=modes[config["table"..mode].mode.selected_index]}) end
  return false,"bad-choice"
end

function M.click(event)
  local v,p=context(event)
  if not v then return end
  local el,root=event.element,v.root
  if el==root.nav.returns or el==root.nav.stations then
    v.tab=el==root.nav.returns and "recovery" or "stations"
    root.filters.search.text=""
    refresh(v,p)
    return
  end
  if el==root.filters.refresh then refresh(v,p);return end
  local tags=el.tags
  if tags.ns~=root_name then return end
  local r,dock,key=selection(v,p)
  local action=tags.action
  local ok,why=false,"stale"
  if action=="enroll" and not r and U.near(p,dock) and tags.unit==dock.unit_number then
    r,why=R.enroll(dock)
    ok=r~=nil
    if ok then key="r"..r.id end
  elseif r and tags.id==r.id and R.get(tags.id,tags.rev,p)==r then
    if action=="my-position" and r.role=="scout" then
      -- A personal draft, never a remote order. Applying it still requires the dock.
      local point=p.physical_position
      if not available(r) then why="busy"
      elseif not local_survey(p,r) then why="scout-local"
      elseif not U.radius("scout",r.dock.position,point) then why="range-point"
      else
        local state=R.state()
        state.markers=state.markers or {}
        state.markers[p.index]={id=r.id,surface=p.physical_surface,force=p.force,point=U.xy(point)}
        paint(v,p,true)
        root.note.caption=L("remembered")
        return
      end
    elseif action=="recover" then
      local dest=v.options[root.body.config.endpoint.selected_index-1]
      if U.near(p,dest) then ok,why=R.recover(r,dest) else why="need-port" end
    elseif action=="retire" then
      if U.near(p,r.body) and (r.phase=="home" or r.phase=="stranded") then
        if root.body.actions.proof.state then R.retire(r,"written-off");ok=true else why="confirm-loss" end
      else why="near-body" end
    elseif U.near(p,r.dock) or ((action=="recall" or action=="rescue") and r.phase=="stranded" and U.near(p,r.body)) then
      if R.validate(r) then ok,why=change(v,p,r,action) end
    else why="near-dock" end
  end
  if ok or why=="stale" or why=="full" then refresh(v,p,key) else paint(v,p,false) end
  root.note.caption=ok and L("ok") or L("why-"..(why or "stale"))
end

function M.tick()
  for index,v in pairs(R.state().views) do
    local p=game.get_player(index)
    if p and p.connected and attached(index,v) then
      if game.tick%120==0 then populate(v,p,v.key) end
      paint(v,p,false)
    else
      M.detach(index)
    end
  end
end

return M
