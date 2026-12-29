-- Only the radar can turn a request into an attempt. Never store this state in
-- blueprint tags or inspect other mods' storage. No new tick handler.
local R={}
local function L(key,...) return {"ore-request."..key,...} end
local function own(p,r)
  return p and p.valid and p.connected and r and r.valid and r.name=="ore-radar"
    and p.force==r.force and p.surface==r.surface
end
local function record(r,make)
  local all=storage.field_requests
  local id=r.unit_number
  local state=all and all[id]
  if state and (state.force~=r.force.index or state.surface~=r.surface.index or state.radar~=r) then
    all[id]=nil; state=nil
  end
  if not state and make then
    all=all or {}; storage.field_requests=all
    state={force=r.force.index,surface=r.surface.index,radar=r,revision=0}
    all[id]=state
    script.register_on_object_destroyed(r)
  end
  return state
end
local function bump(state)
  storage.request_sequence=(storage.request_sequence or 0)+1
  state.revision=storage.request_sequence
end
local function options(p,r)
  local api=remote.interfaces.RSO
  if not (own(p,r) and api and api.radar_panel_v1 and api.open_journal_v1) then return end
  local out=remote.call("RSO","radar_panel_v1",p.index,r)
  if own(p,r) and type(out)=="table" and type(out.choices)=="table" and #out.choices>0 then return out end
end
local function refresh(r)
  for index,radar in pairs(storage.open or {}) do
    if r==radar then
      local p=game.get_player(index)
      if p and p.valid then
        local frame=p.gui.relative["ore-radar-mode"]
        if frame and p.opened==r then R.draw(p,r,frame.inner) end
      end
    end
  end
end
local function assign(r,choice)
  local state=record(r,true)
  bump(state)
  state.order=choice.kind~="nearest" and {kind=choice.kind,value=choice.value,number=state.revision} or nil
  refresh(r)
end
function R.draw(p,r,inner)
  if inner.request then inner.request.destroy() end
  local data=options(p,r)
  if not (data and inner.valid and p.opened==r) then return end
  local pane=inner.add{type="flow",name="request",direction="vertical"}
  local function line(t)
    local e=pane.add{type="label",caption=t}
    e.style.single_line=false; e.style.maximal_width=265
  end
  if data.last then line(data.last) end
  pane.add{type="button",caption=L("journal"),tags={field_request="open"}}
  if R.mode(r)~="survey" then return end
  local state=record(r)
  if state and state.result then line(L("result-"..state.result)) end
  if data.disabled then line(data.disabled); return end
  if #data.choices==1 then line(L("policy")); return end
  local items, selected, values={},1,{}
  for i,choice in ipairs(data.choices) do
    items[i]=choice.caption
    values[i]={kind=choice.kind,value=choice.value}
    local order=state and state.order
    if order and choice.kind==order.kind and choice.value==order.value then selected=i end
  end
  line(L("next"))
  local dropdown=pane.add{type="drop-down",items=items,selected_index=selected,
    tags={field_request="set",revision=state and state.revision or 0,choices=values},tooltip=L("cost")}
  dropdown.style.width=255
end
local function origin(r)
  local p=r.position
  return {x=p.x,y=p.y,unit=r.unit_number}
end
function R.paid(r,mode)
  local force=r.force
  local entry={radar=r,force=force.index,payer=force,surface=r.surface.index}
  local state=record(r)
  if mode=="survey" and state and state.order then
    entry.order=state.order
    entry.origin=origin(r)
    state.order=nil; state.result="paid"; bump(state)
    refresh(r)
  end
  return entry
end
function R.matches(entry,surface,force)
  -- Old queue rows carry neither field. Keep their original behaviour.
  return (not entry.payer or (entry.payer.valid and entry.payer==force))
    and (not entry.force or entry.force==force.index) and (not entry.surface or entry.surface==surface.index)
end
-- Cancelling a mode invalidates its outstanding paid orders without walking
-- the scan queue. Later orders (and ordinary scans) are unaffected.
function R.withdrawn(entry,r)
  local state=record(r)
  return not state or (state.withdrawn and entry.order.number<=state.withdrawn)
end
function R.scan(entry,surface,force)
  local r,order=entry.radar,entry.order
  entry.order=nil -- the resource fallback may wait; this request is already spent
  local api=remote.interfaces.RSO
  local success,outcome
  if order and api and api.survey_order_v1 then
    -- Consume before entering another script. Even a malformed answer may have
    -- placed a marker, so it is terminal, never a request to pay/forecast again.
    entry.tried=true
    local answer=remote.call("RSO","survey_order_v1",surface.index,force.index,r,entry.origin,order)
    if type(answer)~="table" then return true end
    success=answer.status~="empty" and answer.status~="unsupported"
    outcome=answer.status=="marked" and answer.outcome or "empty"
  else
    -- Without a paid priority API, survey from the current radar position.
    local method=api and (api.survey_forecast and "survey_forecast" or api.forecast and "forecast")
    success=not not (method and remote.call("RSO",method,surface.index,force.index,origin(r)))
    outcome=success and "nearest" or "empty"
  end
  if not (r.valid and surface.valid and force.valid and r.force==force and r.surface==surface) then return true end
  local state=record(r)
  if state then state.result=outcome end
  refresh(r)
  return success
end
function R.forget(unit)
  if storage.field_requests then storage.field_requests[unit]=nil end
end
function R.cancel(r,paid)
  local state=record(r)
  if not state then return end
  if paid then state.result="cancelled"; refresh(r)
  else
    state.withdrawn=state.revision
    state.order=nil
    bump(state)
  end
end
function R.clear(si,fi)
  for unit,state in pairs(storage.field_requests or {}) do
    if state.surface==si or state.force==fi then R.forget(unit) end
  end
end
local function action(e)
  local el=e.element
  if not (el and el.valid) then return end
  local tags=el.tags
  if not tags.field_request or (tags.field_request=="set" and e.name~=defines.events.on_gui_selection_state_changed) then return end
  local p=game.get_player(e.player_index)
  local r=storage.open and storage.open[e.player_index]
  if not own(p,r) or p.opened~=r then return end
  local frame=p.gui.relative["ore-radar-mode"]
  if not frame or el.parent~=frame.inner.request then return end
  if tags.field_request=="open" then
    if remote.interfaces.RSO and remote.interfaces.RSO.open_journal_v1 then remote.call("RSO","open_journal_v1",p.index,r) end
    return
  end
  local choice=tags.choices[el.selected_index]
  local opts=options(p,r)
  if not opts or not frame.valid or p.opened~=r then return end
  local state=record(r)
  if choice and R.mode(r)=="survey" and tags.revision==(state and state.revision or 0) then
    for _,v in ipairs(opts.choices) do
      if choice.kind==v.kind and choice.value==v.value then assign(r,v); return end
    end
  end
  p.print(L("conflict")); refresh(r)
end
function R.setup(mode)
  R.mode=mode
  local E=defines.events
  script.on_event({E.on_gui_click,E.on_gui_selection_state_changed},action)
  script.on_event(E.on_runtime_mod_setting_changed,function(e)
    if e.setting~="rso-targeting" and e.setting~="rso-card-view" then return end
    if e.setting=="rso-targeting" then
      for _,s in pairs(storage.field_requests or {}) do
        -- Only uncommitted choices are withdrawn here. The owner checks
        -- the current policy when it consumes a previously paid scan.
        if s.order then s.order=nil; bump(s) end
      end
    end
    local seen={}
    for _,r in pairs(storage.open or {}) do if r.valid and not seen[r.unit_number] then seen[r.unit_number]=true; refresh(r) end end
  end)
  script.on_event(E.on_forces_merged,function(e)
    R.clear(nil,e.source_index)
    -- An operator can remain friendly after a merge. Remove the old panel
    -- without querying another mod partway through its force cleanup.
    for i,r in pairs(storage.open or {}) do
      if not r.valid or r.force==e.destination then
        local p=game.get_player(i)
        local frame=p and p.valid and p.gui.relative["ore-radar-mode"]
        if frame and frame.inner.request then frame.inner.request.destroy() end
      end
    end
  end)
  script.on_event(E.on_force_created,function(e) R.clear(nil,e.force.index) end)
  remote.add_interface("OreRadar-orders",{
    direction=function(index,r,d,revision)
      local p=game.get_player(index)
      local opts=options(p,r)
      if not opts or mode(r)~="survey" then return false end
      local state=record(r)
      if revision~=(state and state.revision or 0) then return false end
      for _,v in ipairs(opts.choices) do
        if v.kind=="direction" and v.value==d then assign(r,v); return true end
      end
      return false
    end,
    revision=function(index,r)
      if not own(game.get_player(index),r) or mode(r)~="survey" then return end
      local state=record(r)
      return state and state.revision or 0
    end
  })
end
return R
