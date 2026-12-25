local M=require('__Paranoidal-Nuclear__.controls.zone-model')
local Z=require('__Paranoidal-Nuclear__.controls.zone')
local D=require('__Paranoidal-Nuclear__.controls.desk')
local H=require('__Paranoidal-Nuclear__.controls.bridge')
local G=require('__Paranoidal-Nuclear__.controls.gallery')
local Fusion=require('__Paranoidal-Nuclear__.controls.helion-ui')
local U={panel='pnuc_zone_panel',editor='pnuc_zone_editor',pool='pnuc_pool_tools'}
local function L(k,...) return {'pnuc-zone.'..k,...} end
local function mw(n) return string.format('%.1f',n) end
local function pct(n) return math.floor(n*100+.5) end
local modes={'auto','economy','manual'}
local function access(p,b)
  return b and b.entity.valid and p.force==b.entity.force and p.controller_type==defines.controllers.character
    and not p.driving and p.physical_surface==b.entity.surface and p.can_reach_entity(b.entity)
end
local function label(f,name,text)
  local x=f.add{type='label',name=name,caption=text or ''}
  x.style.single_line=false;x.style.maximal_width=306
  return x
end
local function row(f,name)
  return f.add{type='flow',name=name,direction='horizontal'}
end
local function button(f,act,text,val)
  return f.add{type='button',caption=text,tags={pnuc_zone=act,value=val}}
end
local function slot_tip(s,c,i)
  local a=c.cells[i];local role=s.layout[i]
  return L('slot',i,L(role),string.char(64+a.group),pct(a.stress),L('tip-'..role))
end
local function summary(b,c)
  return L('summary',mw(b.nominal*c.output),pct(c.efficiency),c.hot,pct(c.duty*(1-c.saving)))
end
local function saves(index)
  storage.pnuc_plans=storage.pnuc_plans or {}
  storage.pnuc_plans[index]=storage.pnuc_plans[index] or {}
  return storage.pnuc_plans[index]
end
function U.close(p)
  Z.players()[p.index]=nil;G.clear_selection(p.index)
  for _,o in pairs({p.gui.screen[U.editor],p.gui.relative[U.panel],p.gui.left[U.pool],p.gui.screen[U.pool]}) do if o.valid then o.destroy() end end
end
function U.remove(index)
  G.clear_selection(index);Z.players()[index]=nil
  if storage.pnuc_plans then storage.pnuc_plans[index]=nil end
  if storage.pnuc_helion_prefs then storage.pnuc_helion_prefs[index]=nil end
end
local function frame(p,v)
  if v.pool then return (v.helion and p.gui.screen or p.gui.left)[U.pool] end
  if v.draft then return p.gui.screen[U.editor] end
  return p.gui.relative[U.panel]
end
local function meter(p,v,b)
  local f=frame(p,v);if not f then return end
  if b.fusion then
    if v.pool then Fusion.refresh(p,f,v,b) else Fusion.exterior(f,v,b,access(p,b)) end
    return
  end
  local e=b.entity
  f.status.caption=L('state-'..(b.reason or 'standby'),b.config.sector)
  if v.pool and f.power_switch then
    f.power_switch.start_reactor.visible=b.stopped==true
    f.power_switch.stop_reactor.visible=not b.stopped
  end
  f.reading.caption=L('reading',mw(b.heat),math.floor(e.temperature),pct(e.neighbour_bonus))
  f.reading.tooltip=L('heat-tip',mw(b.fuelMW or 0))
  f.note.caption=v.note or '';f.note.visible=v.note~=nil
  if f.enter then
    f.eff.caption=L('eff',pct(b.config.efficiency))
    local nearby=access(p,b)
    f.enter.enabled=nearby;f.edit.enabled=nearby
    if not nearby then
      f.note.caption={'pnuc-bridge.'..(p.controller_type==defines.controllers.character and not p.driving and 'hall-door' or 'hall-body')}
      f.note.visible=true
    end
  end
end
function U.panel_open(p,e)
  U.close(p)
  local b=H.bind(e);if not b then return end
  local f=p.gui.relative.add{type='frame',name=U.panel,direction='vertical',caption=L('title'),
    anchor={gui=defines.relative_gui_type.reactor_gui,position=defines.relative_gui_position.right,name=e.name}}
  if b.fusion then
    Fusion.outside(f,b);local v={id=e.unit_number};Z.players()[p.index]=v;meter(p,v,b);return
  end
  label(f,'status');label(f,'reading');label(f,'eff')
  f.add{type='button',name='enter',style='green_button',caption={'pnuc-bridge.enter'},tags={pnuc_zone='enter'}}.style.horizontally_stretchable=true
  f.add{type='button',name='edit',caption=L('edit'),tags={pnuc_zone='edit'}}
  label(f,'note')
  local v={id=e.unit_number};Z.players()[p.index]=v;meter(p,v,b)
end
local function controls(f,b)
  local selector=row(f,'selector')
  selector.add{type='drop-down',name='mode',items={L('auto'),L('economy'),L('manual')},selected_index=1,
    tooltip=L('mode'),tags={pnuc_zone='mode'}}.style.width=180
  button(selector,'plans',L('plans'))
  local plans=f.add{type='flow',name='plans',direction='vertical'};plans.visible=false
  for _,key in ipairs({'factory','power','economical','custom','save'}) do
    local o=button(plans,key,L(key));o.style.horizontally_stretchable=true
  end
  local manual=f.add{type='flow',name='manual',direction='vertical'}
  label(manual,'help',L('depth'))
  for g=1,b.tier do
    local line=row(manual,'bank'..g);line.add{type='label',caption=string.char(64+g)}
    line.add{type='slider',name='depth',minimum_value=0,maximum_value=100,value_step=1,discrete_slider=true,
      tags={pnuc_zone='depth',value=g}}.style.width=190
    line.add{type='label',name='percent'}
  end
end
local function neighbours(f,b)
  local group=row(f,'passages');local seen={}
  local arrows={[defines.direction.north]='↑',[defines.direction.east]='→',[defines.direction.south]='↓',[defines.direction.west]='←'}
  for _,edge in pairs(b.entity.neighbour_connectable_connections) do
    local e=edge.target
    if e and e.valid and Z.tiers[e.name] and e.force==b.entity.force and not seen[e.unit_number] then
      if not next(seen) then group.add{type='label',caption=L('passages')} end
      seen[e.unit_number]=true
      local link=button(group,'passage',arrows[edge.direction] or '→',e.unit_number)
      link.style.width=38;link.tooltip={'',{'pnuc-bridge.enter'},': ',e.localised_name}
    end
  end
end
local function rack(f,t)
  local stock=row(f,'rack')
  for _,role in ipairs(M.roles) do if role~='reflect' or t>1 then
    stock.add{type='sprite-button',style='slot_button',sprite='pnuc-gallery-socket-'..role,name=role,
      tooltip={'',L(role),'\n',L('tip-'..role)},tags={pnuc_zone='tool',value=role}}
  end end
end
local function refresh(p,v,b)
  local f=frame(p,v);if not f then return end
  if b.fusion then return meter(p,v,b) end
  local s=v.draft or b.settings
  local c=v.draft and M.evaluate(s) or b.config
  local grid=v.pool and f or f.body.grid
  local side=v.pool and f or f.body.side
  if v.pool then
    local r=H.room(v.id);if not r or r.retired or r.building then return end
    if v.rev~=b.rev then v.selected=nil;v.undo=nil;v.note=L('changed') end
    local hit=r.by_key[v.hover]
    if not (hit and hit.entity.valid) then v.hover=nil end
    if not v.hidden then G.mark(r,p.index,v.selected,v.hover) end
    local k=v.hover
    if type(k)=='number' then
      local around={''}
      for _,j in ipairs(D.geometry(b.tier)[k].near) do around[#around+1]=' '..j end
      f.help.caption={'',slot_tip(s,c,k),'\n',L('around',around)}
    elseif k then f.help.caption={'',L(k),' ×',b.stock[k],'\n',L('tip-'..k)}
    else f.help.caption=L('pool-help') end
    f.choice.visible=v.selected~=nil
    if v.selected then f.choice.caption=L('selected',type(v.selected)=='number' and ('#'..v.selected) or L(v.selected)) end
    v.rev=b.rev
  else
    for n,indices in ipairs(D.rows(b.tier)) do
      for _,i in ipairs(indices) do
        local slot=grid['row'..n]['slot'..i]
        slot.sprite='pnuc-gallery-socket-'..s.layout[i];slot.number=i
        slot.style=v.selected==i and 'yellow_slot_button' or c.cells[i].stress>.8 and 'red_slot_button' or 'slot_button'
        slot.style.size=38;slot.tooltip=slot_tip(s,c,i)
      end
    end
    side.before.caption=summary(b,b.config)
  end
  local counts=M.remaining(s)
  for _,role in ipairs(M.roles) do
    local o=grid.rack[role]
    if o then
      o.number=counts[role];o.enabled=not counts[role] or counts[role]>0
      o.style=v.selected==role and 'yellow_slot_button' or 'slot_button'
    end
  end
  for i,name in ipairs(modes) do if s.mode==name then side.selector.mode.selected_index=i end end
  side.manual.visible=s.mode=='manual'
  if side.manual.visible then for g=1,s.tier do
    local line=side.manual['bank'..g]
    line.depth.slider_value=c.depth[g];line.percent.caption=c.depth[g]..'%'
  end end
  side.after.caption=summary(b,c)
  side.advice.caption=c.trip and L('state-trip',c.sector) or c.duty==0 and L('state-empty') or c.hot>0 and L('advice',c.sector)
    or s.mode=='economy' and c.saving==0 and L('no-gain') or L('stable')
  meter(p,v,b)
end
local function pool(p,b)
  U.close(p)
  -- The left HUD has its own screen-wide scroll pane. Keep Helion out of it.
  local parent=b.fusion and p.gui.screen or p.gui.left
  local f=parent.add{type='frame',name=U.pool,direction='vertical',caption=L('title')}
  if b.fusion then
    local v={id=b.entity.unit_number,pool=true,helion=true}
    Z.players()[p.index]=v;Fusion.inside(p,f,v,b);return v
  end
  f.style.width=334
  label(f,'status');label(f,'reading')
  local power=row(f,'power_switch')
  power.add{type='button',name='start_reactor',style='green_button',caption=L('start'),tags={pnuc_zone='start'}}
  power.add{type='button',name='stop_reactor',caption=L('stop'),tags={pnuc_zone='stop'}}
  label(f,'help');label(f,'choice')
  rack(f,b.tier);controls(f,b);label(f,'after');label(f,'advice');neighbours(f,b)
  local line=row(f,'actions');button(line,'undo',L('undo'));button(line,'hide',L('hide'))
  label(f,'note')
  local v={id=b.entity.unit_number,pool=true,rev=b.rev};Z.players()[p.index]=v
  refresh(p,v,b);return v
end
function U.open(p,b)
  if H.access(p,b,true) then
    local current=Z.players()[p.index]
    if current and current.pool and current.id==b.entity.unit_number and frame(p,current) then
      current.hidden=nil;frame(p,current).visible=true;refresh(p,current,b);return current
    end
    return pool(p,b)
  end
  if not access(p,b) then return end
  if b.fusion then
    if p.opened~=b.entity then p.opened=b.entity end
    if not p.gui.relative[U.panel] then U.panel_open(p,b.entity) end
    return
  end
  p.opened=nil;U.close(p)
  local v={id=b.entity.unit_number,draft=D.copy(b.settings),rev=b.rev}
  Z.players()[p.index]=v
  local f=p.gui.screen.add{type='frame',name=U.editor,direction='vertical'}
  local bar=row(f,'bar');bar.add{type='label',style='frame_title',caption=b.entity.localised_name}
  local drag=bar.add{type='empty-widget',style='draggable_space_header'};drag.drag_target=f;drag.style.horizontally_stretchable=true;drag.style.height=24
  bar.add{type='sprite-button',style='frame_action_button',sprite='utility/close',tags={pnuc_zone='close'}}
  label(f,'status');label(f,'reading')
  local body=row(f,'body');local grid=body.add{type='flow',name='grid',direction='vertical'}
  grid.style.width=320;grid.style.horizontal_align='center';label(grid,'help',L('help'))
  for n,indices in ipairs(D.rows(b.tier)) do
    local line=row(grid,'row'..n)
    for _,i in ipairs(indices) do
      line.add{type='sprite-button',name='slot'..i,style='slot_button',tags={pnuc_zone='slot',value=i}}
    end
  end
  label(grid,'stock',L('stock'));rack(grid,b.tier)
  local side=body.add{type='flow',name='side',direction='vertical'};side.style.width=320
  controls(side,b);label(side,'current',L('before')).style.font='default-bold';label(side,'before')
  label(side,'forecast',L('after')).style.font='default-bold';label(side,'after');label(side,'advice')
  local actions=row(f,'actions');button(actions,'cancel',L('cancel'));button(actions,'enter',{'pnuc-bridge.enter'})
  button(actions,'apply',L('apply')).style='green_button'
  label(f,'note');refresh(p,v,b);p.opened=f;f.force_auto_center()
end
local function plan(p,b,key)
  if key=='custom' then
    local stored=saves(p.index)[b.tier]
    if M.valid(stored,b.tier) then return M.settings(stored) end
    return nil,L('no-plan')
  end
  local settings,locked=M.program(b,key)
  if not settings then return nil,L('locked',locked) end
  return settings
end
local function change(p,v,b,a,i,value)
  if v.pool and v.rev~=b.rev then
    v.selected=nil;v.undo=nil;v.note=L('changed');refresh(p,v,b);return
  end
  local s=D.copy(v.draft or b.settings);v.note=nil
  if (a=='slot' or a=='remove') and not s.layout[i] then return end
  local modified=false
  if a=='slot' then
    local k=v.selected
    -- Clearing a vacant socket or swapping identical rods is not an edit.
    -- Keep the previous undo and other players' selections in that case.
    if type(k)=='string' then modified=s.layout[i]~=k;s.layout[i]=k
    elseif k and s.layout[k] and s.layout[k]~=s.layout[i] then
      s.layout[i],s.layout[k]=s.layout[k],s.layout[i];modified=true
    end
    if k then v.selected=nil else v.selected=i end
  elseif a=='remove' then
    if s.layout[i]~='empty' then s.layout[i]='empty';modified=true end
    v.selected=nil
  elseif a=='tool' then
    if i~='empty' and (M.remaining(s)[i] or 0)==0 then v.selected=nil;v.note=L('no-stock')
    elseif v.selected==i then v.selected=nil else v.selected=i end
  elseif a=='mode' then
    if not value then return end
    if value=='manual' then s.depth=D.copy(M.evaluate(s).depth) end
    s.mode=value;modified=true
  elseif a=='depth' then
    if s.mode~='manual' or not s.depth[i] or type(value)~='number' or value%1~=0 or value<0 or value>100 then return end
    s.depth[i]=value;modified=true
  elseif a=='undo' then
    if v.undo then s=v.undo;modified=true else v.note=L('no-undo') end
  elseif a=='save' then saves(p.index)[b.tier]=s;v.note=L('saved')
  elseif a=='factory' or a=='power' or a=='economical' or a=='custom' then
    local picked,why=plan(p,b,a)
    if picked then s=picked;modified=true else v.note=why end
  else return end
  if modified then
    v.selected=nil
    if v.pool then
      local previous=b.settings
      if Z.apply(b,s,v.rev) then
        v.rev=b.rev
        if a=='undo' then v.undo=nil else v.undo=previous end
        G.refresh(H.room(v.id),b)
      else v.note=L('changed') end
    else v.draft=s end
  end
  refresh(p,v,b)
end
function U.action(event)
  local p=game.get_player(event.player_index);if not (p and p.valid) then return end
  local v=Z.players()[p.index];if not v then return end
  local f=frame(p,v);local b=Z.get(v.id);local o=event.element;local a,i=o.tags.pnuc_zone,o.tags.value
  -- The old panel can still be visible for one sample after a passage or exit.
  if not f or a=='close' or v.pool and not H.access(p,b,true) or not v.pool and not access(p,b) then U.close(p);return end
  if b.fusion and a~='enter' and a~='hide' then
    if v.pool then Fusion.action(p,f,v,b,a,i,o) end
    return
  end
  if a=='start' or a=='stop' then
    if not v.pool or v.hidden then return end
    if a=='start' then H.start(b) else Z.stop(b) end
    v.note=nil;G.refresh(H.room(v.id),b);meter(p,v,b);return
  end
  if a=='hide' then v.hidden=true;f.visible=false;G.clear_selection(p.index);v.selected=nil;return end
  if a=='enter' then
    local result=H.enter(p,b);v.note={'pnuc-bridge.'..result};v.pending=result=='hall-requested'
    meter(p,v,b);return
  end
  if a=='passage' then
    local dest=Z.get(i)
    local result=dest and dest.entity.valid and H.enter(p,dest,b)
    v.note={'pnuc-bridge.'..(result=='hall-requested' and result or 'passage-failed')}
    meter(p,v,b)
    return
  end
  if a=='edit' or a=='cancel' then U.open(p,b);return end
  if a=='apply' then
    if Z.apply(b,v.draft,v.rev) then U.close(p) else v.note=L('stale');meter(p,v,b) end
    return
  end
  if not (v.pool or v.draft) then return end
  local side=v.pool and f or f.body.side
  if a=='plans' then side.plans.visible=not side.plans.visible;return end
  side.plans.visible=false
  if a=='slot' and event.button==defines.mouse_button_type.right then a='remove' end
  change(p,v,b,a,i,a=='mode' and modes[o.selected_index] or a=='depth' and o.slider_value)
end
function U.hover(event)
  local v=Z.players()[event.player_index];if not v or not v.pool or v.helion or v.hidden then return end
  local p=game.get_player(event.player_index);local b=Z.get(v.id)
  if not H.access(p,b) then return end
  local hit=G.target(H.room(v.id),p.selected)
  v.hover=hit and hit.key
  refresh(p,v,b)
end
function U.click(event)
  if event.in_gui or not H.visit(event.player_index) then return end
  local p=game.get_player(event.player_index);local e=p and p.selected
  if not (e and e.valid) then return end
  local b,_,r=H.instrument(p,e,true);if not b or b.fusion then return end
  local box=e.selection_box;local pos=event.cursor_position
  if pos.x<box.left_top.x or pos.x>box.right_bottom.x or pos.y<box.left_top.y or pos.y>box.right_bottom.y then return end
  local hit=G.target(r,e);if not hit then return end
  local k=hit.key;local v=Z.players()[p.index]
  if not v or v.id~=r.id or not v.pool or not frame(p,v) then v=pool(p,b) end
  if v.hidden then v.hidden=nil;frame(p,v).visible=true end
  v.hover=k
  change(p,v,b,type(k)=='string' and 'tool' or event.input_name=='pnuc-pool-remove' and 'remove' or 'slot',k)
end
function U.tick()
  local viewers=Z.players()
  for index,v in pairs(viewers) do
    local p=game.get_player(index);local b=Z.get(v.id)
    if not (p and p.valid) then U.remove(index)
    elseif not b or not b.entity.valid or not frame(p,v) then U.close(p)
    elseif v.pool then
      if not H.access(p,b) then U.close(p)
      elseif b.fusion then
        if not frame(p,v).stores or frame(p,v).waves or frame(p,v).conditions then pool(p,b)
        elseif not v.hidden then Fusion.refresh(p,frame(p,v),v,b) end
      elseif not frame(p,v).power_switch then pool(p,b)
      elseif v.rev~=b.rev then refresh(p,v,b)
      elseif not v.hidden then meter(p,v,b) end
    elseif v.draft and not access(p,b) or not v.draft and p.opened~=b.entity then U.close(p)
    elseif b.fusion and not frame(p,v).windings then U.panel_open(p,b.entity)
    else meter(p,v,b) end
  end
  for index,visit in pairs(storage.pnuc_external_bridge.visits) do
    if not viewers[index] or not viewers[index].pool then
      local p=game.get_player(index);local b=Z.get(visit.id)
      if H.access(p,b) then pool(p,b) end
    end
  end
end
return U
