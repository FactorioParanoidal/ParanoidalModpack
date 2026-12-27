-- One worker for the whole game. A due automatic contour keeps three slots
-- in four when both lanes are busy. No idle on_tick, no scanning for drills.
local S=require("runtime.samples")
local trend=require("runtime.trend")
local ledger=require("runtime.ledger")
local report=require("runtime.report")
local survey=require("survey")
local M={}
local STEP,MANUAL=30,32
local function L(k,...) return {"rso-log."..k,...} end
function M.period() return settings.global["rso-measure-period"].value*3600 end
function M.limit() return settings.global["rso-observations"].value end
local function state()
  if not storage.rso_sampling then
    storage.rso_sampling={by_id={},by_chunk={},manual={},auto={},summary={}}
  end
  return storage.rso_sampling
end
local function remove(t,w)
  for i,v in ipairs(t) do if v==w then table.remove(t,i); return end end
end
local function row_for(w)
  local b=ledger.get(w.si,w.fi)
  local r=b and b.rows[w.id]
  if r and r.watch==w then return r,b end
end
local function contribution(w,s,sign)
  if w.active then s.active=s.active+sign end
  if w.stale then s.stale=s.stale+sign end
  if w.replace then s.replace=s.replace+sign end
end
local function update(w,removed)
  local all=storage.rso_sampling.summary
  local s=all[w.fi] or {active=0,stale=0,replace=0,n=0}
  if w.counted then contribution(w.counted,s,-1); s.n=s.n-1 end
  if not removed then
    w.replace=not w.retired and (w.requested or (not w.stale and w.state=="exhausted")) or false
    w.counted={active=w.active,stale=w.stale,replace=w.replace}
    contribution(w,s,1); s.n=s.n+1
  end
  s.tick=game.tick; all[w.fi]=s.n>0 and s or nil
end
function M.summary(fi)
  local st=storage.rso_sampling
  local s=st and st.summary[fi]
  if not s or not game.forces[fi] then return end
  return {version=1,tick=s.tick,active=s.active,stale=s.stale,replace=s.replace}
end
local function earlier(a,b) return a.at==b.at and a.id<b.id or a.at<b.at end
local function schedule(st,w,at)
  w.at=at
  local q=st.auto
  local lo,hi=1,#q+1
  while lo<hi do
    local i=math.floor((lo+hi)/2)
    if earlier(q[i],w) then lo=i+1 else hi=i end
  end
  table.insert(q,lo,w)
end
local ticking=false
local function sync()
  local st=storage.rso_sampling
  local needed=st and (#st.manual>0 or #st.auto>0 or st.background~=nil or st.foreground~=nil) or false
  if ticking~=needed then
    script.on_nth_tick(STEP,needed and M.step or nil)
    ticking=needed
  end
end
M.on_load=sync
local function stop(st,w)
  if st.background==w then st.background=nil end
  if st.foreground==w then st.foreground=nil end
  remove(st.manual,w); remove(st.auto,w)
  w.job=nil; w.waiting=nil; w.at=nil
end
-- Admission is evaluated on changes, not per tick. Round-robin by force, then
-- oldest ID, retaining requested subscriptions even when policy suspends them.
function M.reconcile(reset_clock)
  local st=storage.rso_sampling
  if not st then return end
  local groups,ids={},{}
  for _,w in pairs(st.by_id) do
    if w.enabled and not w.retired then
      if not groups[w.fi] then groups[w.fi]={}; ids[#ids+1]=w.fi end
      local group=groups[w.fi]; group[#group+1]=w
    end
  end
  table.sort(ids)
  for _,fi in ipairs(ids) do table.sort(groups[fi],function(a,b) return a.id<b.id end) end
  local capacity=math.floor(M.period()/STEP*0.7)
  local admitted,used,cursor={},0,{}
  for _=1,M.limit() do
    if used==capacity then break end
    for _,fi in ipairs(ids) do
      local group=groups[fi]
      local i=cursor[fi] or 1
      -- One slot per force per round. A long suspended contour must not
      -- block a shorter one when only a few portions remain globally.
      while group[i] and used+#group[i].parts>capacity do i=i+1 end
      local w=group[i]
      if w then
        admitted[w.id]=used; used=used+#w.parts
        i=i+1
      end
      cursor[fi]=i
    end
  end
  for _,w in pairs(st.by_id) do
    local active=admitted[w.id]~=nil
    if active~=w.active or reset_clock then
      if w.active then
        remove(st.auto,w); w.at=nil
        if st.background==w then st.background=nil; w.job=nil end
      end
      w.active=active
      if active and not w.waiting and not w.job then
        schedule(st,w,game.tick+M.period()+admitted[w.id]*STEP)
      end
      update(w)
      local _,b=row_for(w); if b then ledger.changed(b) end
    end
  end
  sync()
end
function M.set_auto(w,on)
  w.enabled=on
  M.reconcile(false)
end
function M.room()
  local st=storage.rso_sampling
  return not st or #st.manual<MANUAL
end
function M.request(w)
  if w.waiting or w.job or w.retired or not M.room() then return false end
  local st=state()
  if w.active then remove(st.auto,w); w.at=nil end
  w.waiting=game.tick
  st.manual[#st.manual+1]=w
  sync()
  return true
end
function M.add(b,r,area,parts,name,owner)
  if r.watch or not M.room() or not ledger.pin(b,r,true) then return end
  local st=state()
  local w={id=r.id,si=b.surface,fi=b.force,area=area,parts=parts,name=name,owner=owner,
    revision=1,stale=true,history={},alerts={},split={},active=false,state="insufficient"}
  r.watch=w; st.by_id[r.id]=w
  local chunks=st.by_chunk[w.si] or {}; st.by_chunk[w.si]=chunks
  for _,part in ipairs(parts) do
    local k=S.key(part.x,part.y)
    chunks[k]=chunks[k] or {}; chunks[k][r.id]=w
  end
  update(w); ledger.changed(b); M.request(w)
  return w
end
local function detach(st,w)
  stop(st,w)
  local chunks=st.by_chunk[w.si]
  for _,part in ipairs(w.parts) do
    local k=S.key(part.x,part.y)
    local list=chunks[k]; list[w.id]=nil
    if not next(list) then chunks[k]=nil end
  end
  if not next(chunks) then st.by_chunk[w.si]=nil end
  st.by_id[w.id]=nil
  update(w,true)
  local r,b=row_for(w)
  if r then r.watch=nil; ledger.changed(b) end
end
function M.remove(w)
  detach(storage.rso_sampling,w)
  M.reconcile(false)
end
function M.clear(si,retired)
  local st=storage.rso_sampling
  if not st then return end
  local changed=false
  for _,w in pairs(st.by_id) do
    if w.si==si or (retired and retired(w.fi)) then detach(st,w); changed=true end
  end
  if changed then M.reconcile(false) end
end
function M.forget_player(index)
  local st=storage.rso_sampling
  if st then for _,w in pairs(st.by_id) do w.alerts[index]=nil end end
  for _,forces in pairs(storage.rso_books or {}) do
    for _,b in pairs(forces) do
      for _,r in pairs(b.rows) do
        if r.assignment and r.assignment.player==index then r.assignment.player=nil; ledger.changed(b) end
      end
    end
  end
end
local function reset(st,w,reason,retire)
  stop(st,w)
  trend.break_series(w,reason)
  w.retired=retire or nil; w.trace=nil
  -- A replacement chunk is not proof that the old stock was mined out.
  if reason=="lost" or retire then w.had_stock=nil end
  if w.active and not retire then schedule(st,w,game.tick+M.period()) end
  if retire then w.active=false end
  local _,b=row_for(w)
  if b then ledger.changed(b) end
  update(w)
end
function M.invalidate(si,reason)
  local st=storage.rso_sampling
  if not st then return end
  for _,w in pairs(st.by_id) do if w.si==si then reset(st,w,reason,true) end end
  M.reconcile(false)
end
local function affected(si,keys,reason,box)
  local st=storage.rso_sampling
  local chunks=st and st.by_chunk[si]
  if not chunks then return end
  local seen={}
  for k in pairs(keys) do
    for id,w in pairs(chunks[k] or {}) do
      local a=w.area
      if not w.retired and not seen[id] and (not box or (a.x1<=box[3] and a.y1<=box[4] and a.x2>box[1] and a.y2>box[2])) then
        seen[id]=true; reset(st,w,reason,false)
      end
    end
  end
  sync()
end
function M.deleted(si,keys) affected(si,keys,"lost") end
function M.new_vein(si,box)
  local keys={}
  for x=math.floor(box[1]/32),math.floor(box[3]/32) do
    for y=math.floor(box[2]/32),math.floor(box[4]/32) do keys[S.key(x,y)]=true end
  end
  affected(si,keys,"growth",box)
end
-- Only already observed contours receive a prompt, never a hidden location or
-- an automatic chapter of the map. A real remeasurement supplies the evidence.
function M.trace(surface,info,name,pos)
  local st=storage.rso_sampling
  local chunks=st and st.by_chunk[surface.index]
  if not chunks then return end
  local x,y=math.floor(pos.x/32),math.floor(pos.y/32)
  local owner
  for _,w in pairs(chunks[S.key(x,y)] or {}) do
    local f=game.forces[w.fi]
    if w.name==name and not w.retired and not w.trace and w.latest and w.latest.finite[name] and f
      and S.contains(w.area,pos) and f.is_chunk_visible(surface,{x,y}) then
      if w.owner and owner==nil then
        local point={x=pos.x,y=pos.y}
        owner=S.owners(surface,info,{point}) and point.owner or false
      end
      if not w.owner or w.owner==owner then
        w.trace=game.tick
        local _,b=row_for(w); if b then ledger.changed(b) end
      end
    end
  end
end
function M.replace(w,on)
  w.requested=on; update(w)
end
local function notify(w,r,surface)
  for index,alert in pairs(w.alerts) do
    local p=game.get_player(index)
    if not p or p.force.index~=w.fi then w.alerts[index]=nil
    elseif p.connected then
      local message,value=trend.transition(alert,w,game.tick)
      if message then
        p.print(L(message,r.id,report.label(w.name),math.ceil(value),report.gps(surface,r)))
        if alert.sound then p.play_sound{path="utility/new_objective"} end
      end
    end
  end
end
local function include(w,r,info,obs)
  if not w.owner then return true end
  return w.owner==obs.owner and (obs.name==r.name or obs.name==r.partner or obs.name==survey.core(info,r.name)
    or obs.name==survey.core(info,r.partner))
end
local function portion(w,r,surface,force,info,snapshot)
  local part=w.parts[snapshot.index]
  local key=S.key(part.x,part.y)
  local rows,problem=S.read(surface,force,part,w.split[key])
  if not rows then
    if problem=="dense" then w.split[key]=true; snapshot.problem="dense" end
    return
  end
  if w.owner and not S.owners(surface,info,rows) then snapshot.problem="unknown"; return end
  snapshot.known=snapshot.known+1
  for _,obs in ipairs(rows) do
    if include(w,r,info,obs) then
      local name=obs.name
      if S.finite(w.si,name) then
        snapshot.finite[name]=(snapshot.finite[name] or 0)+obs.amount
        if name==w.name then
          snapshot.amount=snapshot.amount+obs.amount
          if not snapshot.sample then snapshot.sample={x=obs.x,y=obs.y} end
        end
      else snapshot.points[name]=(snapshot.points[name] or 0)+1 end
    end
  end
  for _,nest in ipairs(surface.find_entities_filtered{area=S.bounds(part),type="unit-spawner",limit=16}) do
    if S.contains(part,nest.position) and nest.force~=force and not force.get_friend(nest.force) then
      snapshot.nests=game.tick; break
    end
  end
end
local function finish(w,r,b,surface,force,snap)
  snap.finish=game.tick; snap.index=nil
  snap.complete=snap.known==#w.parts
  if snap.finish-snap.start>M.period()/10 then snap.complete=false; snap.problem="late" end
  if snap.complete then
    for _,part in ipairs(w.parts) do
      if not S.visible(surface,force,part) then snap.complete=false; snap.problem="lost-view"; break end
    end
  end
  if snap.nests then r.nests=snap.nests end
  if snap.complete then
    if w.trace and w.trace<=snap.start then w.trace=nil end
    w.last_full={finish=snap.finish,amount=snap.amount}
    for name in pairs(snap.finite) do r.seen[name]=snap.finish end
    for name in pairs(snap.points) do r.seen[name]=snap.finish end
    if snap.amount>0 then w.had_stock=true end
  end
  trend.record(w,snap)
  -- An empty arbitrary rectangle is not a depleted mine or a replacement request.
  if w.state=="exhausted" and not w.had_stock then w.state="no-stock" end
  if snap.complete and w.had_stock then notify(w,r,surface) end
  ledger.changed(b); update(w)
end
local function take(st,auto)
  local lane=auto and "background" or "foreground"
  local w=st[lane]
  if not w then
    local q=auto and st.auto or st.manual
    w=table.remove(q,1)
    st[lane]=w
    w.job={start=game.tick,index=1,known=0,amount=0,finite={},points={},revision=w.revision}
    w.waiting=nil
  end
  return w,lane
end
function M.step()
  local st=storage.rso_sampling
  local due=st.background or (st.auto[1] and st.auto[1].at<=game.tick)
  local manual=st.foreground or st.manual[1]
  if not due and not manual then return end
  local w,lane=take(st,due and (not manual or game.tick%(STEP*4)~=0))
  local r,b=row_for(w)
  local surface,force=game.get_surface(w.si),game.forces[w.fi]
  local snap=w.job
  local info=surface and M.info(surface)
  if st.by_id[w.id]~=w or w.job~=snap then return end
  if not (r and not r.stale and force and force.valid and info and surface.valid and S.finite(w.si,w.name)) then
    reset(st,w,"model",true); M.reconcile(false); return
  end
  portion(w,r,surface,force,info,snap)
  snap.index=snap.index+1
  if snap.index>#w.parts then
    local due_at=w.at
    w.job=nil; st[lane]=nil
    finish(w,r,b,surface,force,snap)
    if w.active then
      local at=(due_at or snap.start)+M.period()
      schedule(st,w,at>game.tick and at or game.tick+M.period())
    end
    sync()
  end
end
function M.setup(info)
  M.info=info
  script.on_event(defines.events.on_runtime_mod_setting_changed,function(e)
    if e.setting=="rso-observations" or e.setting=="rso-measure-period" then M.reconcile(e.setting=="rso-measure-period") end
  end)
end
return M
