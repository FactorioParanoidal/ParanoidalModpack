-- Only the player's view (not station choices, paid scans or readings) is personal.
local ledger = require("runtime.ledger")
local report = require("runtime.report")
local orders = require("runtime.orders")
local access = require("runtime.access")
local rules = require("runtime.rules")
local M = {}
local NAME, PAGE = "rso_exploration_journal", 12
local panels, order = {}, {}
local TOOL = "rso-survey-tool"
local function L(key, ...) return {"rso-log." .. key, ...} end
local function label(parent, caption, width)
  local e = parent.add{type="label", caption=caption}
  e.style.single_line = false
  if width then e.style.maximal_width = width end
  return e
end
local function line(parent)
  return parent.add{type="flow", direction="horizontal"}
end
local function button(parent, action, caption, id, enabled, tip)
  local e = parent.add{type="button", caption=caption, tags={rso=action, id=id}, tooltip=tip}
  e.style.minimal_width = 28
  if enabled == false then e.enabled = false end
  return e
end
M.ui = {label=label, line=line, button=button, L=L}
function M.panel(name, api)
  panels[name] = api
  order[#order+1] = name
end

local function views()
  storage.rso_views = storage.rso_views or {}
  return storage.rso_views
end
local function current(p)
  local v = storage.rso_views and storage.rso_views[p.index]
  if v and v.force == p.force.index and v.surface == p.surface.index then return v end
end
local function close(p, forget)
  if not (p and p.valid) then return end
  local frame = p.gui.screen[NAME]
  if frame then frame.destroy() end
  local v = storage.rso_views and storage.rso_views[p.index]
  if v then
    if v.pick and p.cursor_stack and p.cursor_stack.valid_for_read and p.cursor_stack.name==TOOL then p.cursor_stack.clear() end
    v.radar, v.pick = nil, nil
    for _, api in pairs(panels) do if api.close then api.close(v) end end
    if forget then storage.rso_views[p.index] = nil end
  end
end
M.close = close
M.ui.close = close

local function holding(p)
  local cursor=p.cursor_stack
  return cursor and cursor.valid_for_read and cursor.name==TOOL
end
-- All world gestures are explicit, one-shot and tied to the initiating view.
-- Never replace a blueprint, a ghost or someone else's selection tool.
function M.ui.pick(c,kind,tip,id)
  local p,v=c.player,c.view
  if not p.cursor_stack or not p.is_cursor_empty() or p.cursor_ghost then p.print(L("empty-cursor")); return false end
  local request={kind=kind,id=id,revision=c.book.revision,radar=v.radar,tick=game.tick}
  if not p.cursor_stack.set_stack{name=TOOL,count=1} then p.print(L("empty-cursor")); return false end
  close(p)
  v.pick=request
  c.dismiss=true
  p.print(tip)
  return true
end

local function reference(c)
  local v = c.view
  if v.reference then return v.reference end
  if v.radar and v.radar.valid and v.radar.force == c.player.force and v.radar.surface==c.surface then return v.radar.position end
  return c.player.position
end
M.ui.reference = reference

local function supply(c, parent, row, name, width)
  local core = report.possible_core(c,row,name)
  local known = row.seen[name]
  label(parent, known and L("seen-at",report.label(name),math.floor((game.tick-known)/3600)) or L("expected",report.label(name)), width)
  label(parent, report.supply(name, true), width)
  if core and (row.seen[core] or (row.core and name == row.name)) then
    label(parent, L(row.seen[core] and "observed-core" or "possible-core", report.supply(core)), width)
  end
end
local function card(c, parent, row, width)
  local t = parent.add{type="frame", direction="vertical", style="inside_shallow_frame_with_padding"}
  t.style.width = width
  local w = width - 32
  local from=reference(c)
  label(t, L("heading", row.id, report.label(row.name), report.distance(from, row)), w).style.font="default-bold"
  local gps=report.gps(c.surface,row)
  if from.x~=row.x or from.y~=row.y then gps={"",L("dir-"..orders.sector(row.x-from.x,row.y-from.y))," · ",gps} end
  label(t,gps,w)
  label(t, report.status(row), w)
  if row.estimate then
    label(t, L("base", report.description(row)), w)
    if report.boost(c.surface,row.name) or (row.partner and report.boost(c.surface,row.partner)) then label(t,L("boost"),w) end
  end
  label(t,L("age",math.floor((game.tick-row.tick)/3600)),w)
  supply(c, t, row, row.name, w)
  if row.partner then
    supply(c,t,row,row.partner,w)
    local a,b=prototypes.entity[row.name],prototypes.entity[row.partner]
    if a and b then
      local fa,fb=a.mineable_properties.required_fluid,b.mineable_properties.required_fluid
      if fa and fb and fa~=fb then label(t,L("possible-mix"),w) end
    end
  end
  for _, name in ipairs(order) do
    local api = panels[name]
    if api.detail then api.detail(c,t,row,w) end
  end
  local actions = line(t)
  button(actions, "pin", L(row.pin and "release" or "pin"), row.id)
  button(actions, "reserve", L(row.reserve and "unreserve" or "reserve"), row.id, not row.stale or row.reserve)
  button(t,"why",L(c.view.why==row.id and "hide-rules" or "why"),row.id)
  if c.view.why==row.id then rules.draw(c,t,row,w) end
end

local function filter(c, r)
  local v = c.view
  if v.kind and r.name ~= v.kind and r.partner ~= v.kind then return false end
  if v.filter == "reserve" then return r.reserve end
  if v.filter == "reagent" then
    local a, b = prototypes.entity[r.name], r.partner and prototypes.entity[r.partner]
    return (a and a.mineable_properties.required_fluid) or (b and b.mineable_properties.required_fluid)
  end
  if v.filter == "pins" then return r.pin end
  if v.filter == "core" then
    for _, n in pairs(c.info.cores or {}) do if r.seen[n] then return true end end
    return false
  end
  return true
end
local function cards(c, parent)
  local v, b = c.view, c.book
  c.map=c.surface.map_gen_settings
  local enabled=access.enabled(c.map,"rso-fields")
  if not enabled then label(parent,L("disabled"),c.width) end
  local f = line(parent)
  for _, key in ipairs({"all", "reagent", "reserve", "pins", "core"}) do
    button(f, "filter", L(key), key, v.filter ~= key)
  end
  local resource = line(parent)
  label(resource, L("filter"))
  local choices = {L("all")}
  local selected = 1
  for i, name in ipairs(c.info.resources) do
    choices[#choices+1] = report.label(name)
    if v.kind == name then selected = i+1 end
  end
  if selected==1 then v.kind=nil end -- the selected prototype may have been removed
  resource.add{type="drop-down", name="rso_kind", items=choices, selected_index=selected, tags={rso="kind"}}
  button(resource,"origin",L("origin"))
  local list = {}
  for i=#b.ids,1,-1 do
    local row = b.rows[b.ids[i]]
    if filter(c,row) then list[#list+1] = row end
  end
  if #list == 0 then
    if enabled or #b.ids>0 then label(parent,L(#b.ids==0 and "empty" or "no-match"),c.width) end
    return
  end
  local pages = math.ceil(#list/PAGE)
  v.page = math.max(1, math.min(v.page or 1,pages))
  if not b.rows[v.first] or not filter(c,b.rows[v.first]) then v.first = list[1].id end
  if v.second == v.first or not b.rows[v.second] or not filter(c,b.rows[v.second]) then v.second = nil end
  c.first, c.second = b.rows[v.first], b.rows[v.second]
  local duo = v.second and c.width >= 680
  local cols = duo and line(parent) or parent
  local width = duo and math.floor((c.width-10)/2) or c.width
  card(c,cols,c.first,width)
  if c.second then card(c,cols,c.second,width) end
  for _, name in ipairs(order) do if panels[name].pair then panels[name].pair(c,parent) end end
  local controls = line(parent)
  button(controls,"previous","◀",nil,v.page > 1)
  label(controls, v.page .. " / " .. pages)
  button(controls,"next","▶",nil,v.page < pages)
  button(controls,"single",L("single-view"),nil,v.second~=nil)
  local grid = parent.add{type="table", column_count=3}
  for i=(v.page-1)*PAGE+1,math.min(v.page*PAGE,#list) do
    local row = list[i]
    button(grid,"first","A",row.id,v.first ~= row.id,L("select"))
    button(grid,"second","B",row.id,v.first ~= row.id and v.second ~= row.id,L("compare"))
    label(grid,L("row", row.pin and "★" or "",row.id,report.label(row.name),report.distance(reference(c),row),report.status(row)),c.width-95)
  end
end

local function context(p,v)
  local info = M.info(p.surface)
  if not info or not p.valid or v.force ~= p.force.index or v.surface ~= p.surface.index then return end
  return {player=p, surface=p.surface, info=info, view=v, book=ledger.get(v.surface,v.force,true), ui=M.ui}
end
local function draw(c)
  local p, v, b = c.player, c.view, c.book
  local frame = p.gui.screen[NAME]
  if not frame then return end
  local width = math.max(320,math.min(880,math.floor(p.display_resolution.width / p.display_scale)-100))
  local height = math.max(200,math.min(800,math.floor(p.display_resolution.height / p.display_scale)-130))
  frame.style.maximal_height = height + 72
  local scroll = frame.body
  scroll.style.width, scroll.style.maximal_height = width, height
  local reset = v.reset_scroll
  v.reset_scroll = nil
  scroll.clear()
  c.width, v.revision = width-38, b.revision
  if not panels[v.tab] then v.tab = "cards" end
  local tabs = line(scroll)
  button(tabs,"tab",L("cards"),"cards",v.tab~="cards")
  for _,name in ipairs(order) do button(tabs,"tab",L(name),name,v.tab~=name) end
  if v.tab == "cards" then cards(c,scroll) else panels[v.tab].draw(c,scroll) end
  if reset and scroll.valid then scroll.scroll_to_top() end
end
function M.refresh(p)
  local v = current(p)
  if not v or not p.gui.screen[NAME] then return end
  local c = context(p,v)
  if c then draw(c) else close(p,true) end
end
function M.open(index, radar, resume)
  local p = game.get_player(index)
  if not (p and p.valid and p.connected) then return false end
  if not M.info(p.surface) then if p.valid then p.print(L("unavailable")) end; return false end
  if not p.valid then return false end
  if radar and not (radar.valid and radar.name=="ore-radar" and radar.surface==p.surface and radar.force==p.force) then return false end
  local v = current(p) or {surface=p.surface.index, force=p.force.index, filter="all", tab="cards"}
  if radar and not resume then v.tab="cards"; v.reference=nil end
  if v.pick then
    v.pick=nil
    if holding(p) then p.cursor_stack.clear() end
  end
  views()[index] = v
  v.radar = radar
  local frame = p.gui.screen[NAME]
  if not frame then
    frame = p.gui.screen.add{type="frame",name=NAME,direction="vertical"}
    local title = line(frame)
    title.add{type="label",style="frame_title",caption=L("title",p.surface.localised_name)}.ignored_by_interaction=true
    local drag=title.add{type="empty-widget",style="draggable_space_header"}
    drag.style.horizontally_stretchable=true; drag.style.height=24; drag.drag_target=frame
    button(title,"refresh",L("refresh"))
    title.add{type="sprite-button",style="frame_action_button",sprite="utility/close",tags={rso="close"}}
    frame.add{type="scroll-pane", name="body", direction="vertical", horizontal_scroll_policy="auto"}
    frame.auto_center=true
    p.opened=frame
    if not (p.valid and frame.valid and p.opened==frame) then return false end
  end
  M.refresh(p)
  return true
end

local function selected(e)
  if e.item~=TOOL then return end
  local p=game.get_player(e.player_index)
  local v=p and current(p)
  local request=v and v.pick
  if not (request and e.surface.valid and p.surface==e.surface) then return end
  v.pick=nil
  if holding(p) then p.cursor_stack.clear() end
  local c=context(p,v)
  if not c then return end
  if game.tick-request.tick>18000 then p.print(L("expired-selection"))
  else
    for _,name in ipairs(order) do
      local api=panels[name]
      if api.pick and api.pick(c,request,e) then break end
    end
  end
  if not (p.valid and p.connected and current(p)==v) then return end
  local r=request.radar
  if not (r and r.valid and r.force==p.force and r.surface==p.surface) then r=nil end
  if not p.opened then M.open(p.index,r,true) end
end

local function event(e)
  local el = e.element
  if not (el and el.valid) then return end
  if e.name==defines.events.on_gui_click and el.type~="button" and el.type~="sprite-button" then return end
  local tag=el.tags
  if not tag.rso then return end
  local p=game.get_player(e.player_index)
  local v=p and current(p)
  if not v then return end
  local frame=p.gui.screen[NAME]
  if not (frame and p.opened == frame) then return end
  local root=el
  while root and root~=frame do root=root.parent end
  if not root then return end
  local k, id = tag.rso,tag.id
  if k=="close" then close(p); return end
  local c=context(p,v)
  if not c then close(p,true); return end
  local b=c.book
  local row=id and b.rows[id]
  if k=="tab" then v.tab=id; v.reset_scroll=true
  elseif k=="kind" then v.kind=c.info.resources[el.selected_index-1]; v.page=1
  elseif k=="filter" then v.filter=id; v.page=1
  elseif k=="origin" then v.reference = {x=p.position.x,y=p.position.y}
  elseif k=="previous" then v.page=v.page-1
  elseif k=="next" then v.page=v.page+1
  elseif k=="first" and row then v.first=id; v.reset_scroll=true
  elseif k=="second" and row then v.second=id; v.reset_scroll=true
  elseif k=="single" then v.second=nil
  elseif k=="why" and row then if v.why==id then v.why=nil else v.why=id end
  elseif k=="refresh" then -- redraw using the latest revision
  elseif v.revision~=b.revision then p.print(L("conflict"))
  elseif k=="pin" and row then
    if not ledger.pin(b,row,not row.pin) then p.print(L("pins-full")) end
  elseif k=="reserve" and row then
    if row.reserve then row.reserve=nil
    elseif not row.stale and ledger.pin(b,row,true) then row.reserve=true
    else p.print(L("pins-full")) end
    ledger.changed(b)
  else
    for _,panel in ipairs(order) do
      if panels[panel].handle(c,k,id,el) then break end
    end
  end
  if p.valid and not c.dismiss then M.refresh(p) end
end

local function discard(si,retired)
  for index,v in pairs(storage.rso_views or {}) do
    if v.surface==si or (retired and retired(v.force)) then
      local p=game.get_player(index)
      if p then close(p,true)
      else
        for _,api in pairs(panels) do if api.close then api.close(v) end end
        storage.rso_views[index]=nil
      end
    end
  end
end
function M.clear_surface(si) discard(si) end
function M.retire(retired) discard(nil,retired) end
function M.setup(info)
  M.info=info
  local E=defines.events
  script.on_event({E.on_player_selected_area,E.on_player_alt_selected_area},selected)
  script.on_event(E.on_player_cursor_stack_changed,function(e)
    local v=storage.rso_views and storage.rso_views[e.player_index]
    if v and v.pick then
      local p=game.get_player(e.player_index)
      if not p or not holding(p) then v.pick=nil end
    end
  end)
  script.on_event({E.on_gui_click,E.on_gui_selection_state_changed}, event)
  script.on_event(E.on_gui_closed,function(e)
    if e.element and e.element.valid and e.element.name==NAME then close(game.get_player(e.player_index)) end
  end)
  script.on_event({E.on_player_left_game,E.on_player_changed_force,E.on_player_changed_surface,E.on_player_died,E.on_player_controller_changed},function(e)
    local p=game.get_player(e.player_index)
    -- Switching to remote view to draw a line is not a cancellation when
    -- the cursor, force and surface are still those of the original request.
    if p and e.name==E.on_player_controller_changed and p.controller_type==defines.controllers.remote then
      local v=current(p)
      if v and v.pick and holding(p) then return end
    end
    if p then close(p,e.name==E.on_player_changed_force or e.name==E.on_player_changed_surface) end
    if e.name==E.on_player_changed_force and M.forget_player then M.forget_player(e.player_index) end
  end)
  script.on_event(E.on_player_removed,function(e)
    local v=storage.rso_views and storage.rso_views[e.player_index]
    if v then
      for _,api in pairs(panels) do if api.close then api.close(v) end end
      storage.rso_views[e.player_index]=nil
    end
    if M.forget_player then M.forget_player(e.player_index) end
  end)
  script.on_event({E.on_player_display_resolution_changed,E.on_player_display_scale_changed},function(e)
    local p=game.get_player(e.player_index)
    if p then M.refresh(p) end
  end)
  commands.add_command("rso-journal",L("help"),function(cmd) if cmd.player_index then M.open(cmd.player_index) end end)
end
return M
