local measure=require("runtime.measure")
local ledger=require("runtime.ledger")
local report=require("runtime.report")
local S=require("runtime.samples")
local M={}
local function L(k,...) return {"rso-log."..k,...} end
local floor=math.floor
local function rounded(x) return floor(x+0.5) end
local function elapsed(tick) return floor((game.tick-tick)/60) end
local function named(row,name)
  return row.name==name or row.partner==name
end
local function reserves(b,w)
  local ids={}
  for _,id in ipairs(b.ids) do
    local r=b.rows[id]
    if r~=b.rows[w.id] and r.reserve and not r.stale and named(r,w.name) then ids[#ids+1]=id end
  end
  return ids
end
function M.close(v) v.removing=nil end
function M.detail(c,parent,r,width)
  local u,w=c.ui,r.watch
  if w then
    local l=w.latest
    if l then
      u.label(parent,L(l.complete and not w.stale and "stock" or "old-stock",report.label(w.name),l.amount,
        l.known,#w.parts,elapsed(l.finish)),width)
    end
    if w.minutes and not w.stale then u.label(parent,L("eta",rounded(w.minutes),rounded(w.rate),rounded(w.fast),rounded(w.slow)),width) end
    if w.trace then u.label(parent,L("trace"),width) end
    if w.replace then u.label(parent,L("replacement"),width) end
  end
  u.button(parent,"watch-site",L(w and "readings" or "measure"),r.id,not r.stale or w~=nil)
end
local function resources(c,parent)
  local v=c.view
  local items,names,idx={},{},1
  local first=c.book.rows[v.first]
  local selected=v.resource or (first and first.name)
  for _,name in ipairs(c.info.resources) do
    if S.finite(c.surface.index,name) then
      names[#names+1]=name; items[#items+1]=report.label(name)
      if name==selected then idx=#names end
    end
  end
  if #names==0 then return end
  v.resource=names[idx]
  local f=c.ui.line(parent)
  c.ui.label(f,L("observe"))
  f.add{type="drop-down",items=items,selected_index=idx,tags={rso="watch-kind",names=names}}
  c.ui.button(f,"new-area",L("new-area"),nil,measure.room(),L("territory"))
  if first and first.owner and not first.watch and not first.stale and named(first,v.resource) then
    c.ui.button(parent,"new-field",L("new-field",first.id),first.id,measure.room(),L("field-hint"))
  end
end
local function snapshots(c,parent,w)
  local u=c.ui
  local l=w.latest
  local a=w.area
  u.label(parent,L("contour",w.owner and L("by-owner") or L("by-area"),a.x1,a.y1,a.x2-1,a.y2-1,#w.parts,w.revision),c.width)
  if w.job then u.label(parent,L("progress",w.job.index-1,#w.parts),c.width)
  elseif w.waiting then u.label(parent,L("queued"),c.width)
  elseif w.active and w.at then
    if w.at<game.tick then u.label(parent,L("late"),c.width)
    else u.label(parent,L("next-reading",math.ceil((w.at-game.tick)/60)),c.width) end
  end
  if w.trace then u.label(parent,L("trace"),c.width) end
  if not l then u.label(parent,L("no-reading"),c.width); return end
  u.label(parent,L(l.complete and not w.stale and "stock" or "old-stock",report.label(w.name),l.amount,l.known,#w.parts,elapsed(l.finish)),c.width)
  if not l.complete and w.last_full then
    u.label(parent,L("last-full",w.last_full.amount,elapsed(w.last_full.finish)),c.width)
  end
  if l.known==0 then u.label(parent,L("fog"),c.width) end
  for _,name in ipairs(S.sorted(l.finite)) do
    if name~=w.name then u.label(parent,L("other-ore",report.label(name),l.finite[name],report.supply(name)),c.width) end
  end
  for _,name in ipairs(S.sorted(l.points)) do u.label(parent,L("points",report.label(name),l.points[name],report.supply(name)),c.width) end
  if l.sample and not w.stale then u.label(parent,L("sample-point",report.gps(c.surface,l.sample)),c.width) end
  if #w.history>0 then
    local text={"",L("history")}
    for i,rec in ipairs(w.history) do
      text[#text+1]=i==1 and " " or " · "
      text[#text+1]=L("reading",rec.amount,elapsed((rec.start+rec.finish)/2))
    end
    u.label(parent,text,c.width)
  end
  if w.reset and w.reset~=w.state then u.label(parent,L(w.reset),c.width) end
  if w.state=="running" then u.label(parent,L("eta",rounded(w.minutes),rounded(w.rate),rounded(w.fast),rounded(w.slow)),c.width)
  else u.label(parent,L(w.state),c.width) end
end
local function alerts(c,parent,w)
  local u=c.ui
  local alert=w.alerts[c.player.index]
  u.label(parent,L("personal"),c.width).style.font="default-bold"
  local f=u.line(parent)
  f.add{type="textfield",name="threshold",numeric=true,allow_negative=false,allow_decimal=false,
    text=tostring(alert and alert.limit or 210)}.style.width=106
  u.button(f,"minutes",L("minutes"),w.id,true,L("minutes-hint"))
  u.button(f,"units",L("units"),w.id,true,L("units-hint"))
  if alert then
    u.button(f,"alarm-off",L("off"),w.id)
    u.label(parent,L("alarm",alert.limit,L(alert.mode),L(alert.latched and "muted" or "armed")),c.width)
    f=u.line(parent)
    u.button(f,"sound",L(alert.sound and "sound-on" or "sound-off"),w.id)
    u.button(f,"rearm",L("rearm"),w.id,alert.latched==true)
    u.button(f,"snooze",L("snooze"),w.id,alert.latched==true,L("snooze-hint"))
  end
end
local function reserve(c,parent,w)
  local u=c.ui
  local list=reserves(c.book,w)
  local f=u.line(parent)
  u.button(f,"replace",L(w.requested and "cancel-request" or "ask"),w.id)
  u.button(f,"find-reserve",L("show-reserves"),w.id)
  if w.requested then u.label(parent,L("request-posted"),c.width) end
  if #list==0 then u.label(parent,L("no-reserve"),c.width); return end
  local labels={L("unlinked")}; local index=1
  for i,id in ipairs(list) do
    local r=c.book.rows[id]
    labels[i+1]=L(report.backup(r,w.name),id,report.label(w.name))
    if id==w.backup then index=i+1 end
  end
  f=u.line(parent)
  u.label(f,L("fallback"))
  f.add{type="drop-down",items=labels,selected_index=index,tags={rso="backup-id",id=w.id,ids=list}}
  if index>1 then u.button(f,"view-reserve",L("view-reserve"),list[index-1]) end
end
function M.draw(c,parent)
  local u,v,b=c.ui,c.view,c.book
  u.label(parent,L("watch-help",measure.limit(),measure.period()/3600),c.width)
  resources(c,parent)
  local choices,ids,selected={},{},1
  for _,id in ipairs(b.ids) do
    local r=b.rows[id]
    if r.watch then
      ids[#ids+1]=id
      choices[#ids]=L("watch-name",id,report.label(r.watch.name),L(r.watch.retired and "stale" or r.watch.active and "active" or r.watch.enabled and "suspended" or "manual"))
      if v.watch==id then selected=#ids end
    end
  end
  if #ids==0 then u.label(parent,L("no-contours"),c.width); return end
  v.watch=ids[selected]
  parent.add{type="drop-down",items=choices,selected_index=selected,tags={rso="watch-id",ids=ids}}
  local row=b.rows[v.watch]; local w=row.watch
  local f=u.line(parent)
  u.button(f,"read",L("measure"),row.id,not w.waiting and not w.job and not w.retired)
  u.button(f,"auto",L(w.enabled and "pause" or "subscribe"),row.id,not w.retired and (w.enabled or measure.limit()>0))
  u.button(f,"remove-watch",L(v.removing==row.id and "confirm-remove" or "remove-watch"),row.id,true,L("remove-hint"))
  if w.enabled and not w.active then u.label(parent,L("capacity"),c.width) end
  snapshots(c,parent,w)
  if not w.retired then reserve(c,parent,w); alerts(c,parent,w) end
end
function M.pick(c,request,e)
  local field=request.kind=="new-field"
  if not field and request.kind~="new-area" then return false end
  local area=S.box(e.position,e.cursor_position)
  local parts=S.parts(area,16)
  local p,v,b=c.player,c.view,c.book
  if not parts then p.print(L("smaller")); return true end
  local name=v.resource
  if not name or not S.finite(c.surface.index,name) then p.print(L("conflict")); return true end
  if not measure.room() then p.print(L("busy")); return true end
  local r=field and b.rows[request.id]
  if field and not (r and not r.stale and not r.watch and named(r,name) and r.owner and request.revision==b.revision) then
    p.print(L("conflict")); return true
  end
  local visible=false
  for _,part in ipairs(parts) do if S.visible(c.surface,p.force,part) then visible=true; break end end
  if not visible then p.print(L("fog")); return true end
  if not r then
    if not ledger.can_pin(b) then p.print(L("pins-full")); return true end
    r=ledger.area(b,area,name)
  end
  if not measure.add(b,r,area,parts,name,r.owner) then p.print(L("pins-full")); return true end
  v.watch=r.id; v.first=r.id; v.kind=nil; v.filter="all"; v.tab="readings"
  return true
end
function M.handle(c,k,id,el)
  local p,v,b=c.player,c.view,c.book
  local r=id and b.rows[id]
  local w=r and r.watch
  if k~="remove-watch" then v.removing=nil end
  if k=="watch-site" and r then
    v.tab="readings"; v.watch=r.id; v.first=r.id; v.resource=w and w.name or r.name; v.reset_scroll=true
  elseif k=="watch-kind" then v.resource=el.tags.names[el.selected_index]
  elseif k=="watch-id" then v.watch=el.tags.ids[el.selected_index]
  elseif k=="new-area" or k=="new-field" then c.ui.pick(c,k,L("drag-box"),id)
  elseif k=="view-reserve" and r then v.tab="cards"; v.kind=nil; v.filter="all"; v.first=r.id; v.second=nil
  elseif not w or w.id~=v.watch then return false
  elseif k=="remove-watch" then
    if v.removing==id then measure.remove(w); v.watch=nil; v.removing=nil else v.removing=id end
  elseif w.retired then return false
  elseif k=="read" then if not measure.request(w) then p.print(L("busy")) end
  elseif k=="auto" then measure.set_auto(w,not w.enabled); ledger.changed(b)
  elseif k=="minutes" or k=="units" then
    local n=tonumber(el.parent.threshold.text)
    if not n or n%1~=0 or n<1 or n>9007199254740991 or (k=="minutes" and (n<30 or n>360 or n%15~=0)) then
      p.print(L("bad-threshold")); return true
    end
    local old=w.alerts[p.index]
    if not (old and old.mode==k and old.limit==n) then w.alerts[p.index]={mode=k,limit=n,sound=old and old.sound} end
  elseif k=="alarm-off" then w.alerts[p.index]=nil
  elseif k=="sound" and w.alerts[p.index] then local a=w.alerts[p.index]; a.sound=not a.sound
  elseif k=="rearm" and w.alerts[p.index] then local a=w.alerts[p.index]; a.latched=nil; a.snooze=nil; a.above=0
  elseif k=="snooze" and w.alerts[p.index] then w.alerts[p.index].snooze=game.tick+15*3600
  elseif k=="replace" then measure.replace(w,not w.requested); ledger.changed(b)
  elseif k=="find-reserve" then v.tab="cards"; v.kind=w.name; v.filter="reserve"; v.page=1; v.reset_scroll=true
  elseif k=="backup-id" then
    local other=el.tags.ids[el.selected_index-1]
    local backup=b.rows[other]
    if not other or (backup and backup.reserve and not backup.stale and named(backup,w.name) and other~=id) then
      w.backup=other; ledger.changed(b)
    end
  else return false end
  return true
end
return M
