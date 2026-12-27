-- Paid directions, assignments and archive leads are knowledge, never credits.
local ledger = require("runtime.ledger")
local report = require("runtime.report")
local orders = require("runtime.orders")
local access = require("runtime.access")
local M = {}
local RUINS = "AbandonedRuins-paranoidal"
local RADAR = "OreRadar-orders"
local templates = {"pd-geologist-box","pd-miners-village","pd-prospect-drill","pd-mining-camp"}
local function L(k,...) return {"rso-log."..k,...} end
local function key(x,y) return math.floor(x/32)..":"..math.floor(y/32) end

-- Only successful placements retain links. A token is private to the pending
-- record in Ruins. No association by proximity, discovery count or radar signal.
function M.spawn(surface, site, x, y, size, half, iface)
  local si, pos = surface.index, {x=x,y=y}
  if not (iface.spawn_linked_mine and iface.get_mine_discovered_event and M.event) then
    return remote.call(RUINS,"spawn_mine",si,pos,size)==true
  end
  storage.rso_serial=(storage.rso_serial or 0)+1
  local token="rso:"..si..":"..storage.rso_serial
  local identity=storage.surfaces[si]
  local created=remote.call(RUINS,"spawn_linked_mine",si,pos,size,token)
  if created~=true or not surface.valid or storage.surfaces[si]~=identity then return false end
  storage.rso_links=storage.rso_links or {}
  local links=storage.rso_links[si] or {}; storage.rso_links[si]=links
  local k=key(x,y)
  local chunk=links[k] or {}; links[k]=chunk
  chunk[token]={x=x,y=y,half=half,direction=orders.sector(site.x-x,site.y-y),owner=site.owner}
  return true
end
function M.deleted(si,p)
  local links=storage.rso_links and storage.rso_links[si]
  if not links then return end
  -- Ruins retires the whole record when any chunk intersects [-half, half).
  -- Largest mine half-size is 16. Only nine centre buckets can overlap.
  local x,y=p.x*32,p.y*32
  for dx=-1,1 do for dy=-1,1 do
    local k=(p.x+dx)..":"..(p.y+dy)
    local chunk=links[k]
    if chunk then
      for token,a in pairs(chunk) do
        local h=a.half or 0
        if (dx==0 and dy==0) or (a.x+h>x and a.x-h<x+32 and a.y+h>y and a.y-h<y+32) then chunk[token]=nil end
      end
      if not next(chunk) then links[k]=nil end
    end
  end end
end
function M.clear(si) if storage.rso_links then storage.rso_links[si]=nil end end
local function discovered(e)
  if type(e.x)~="number" or type(e.y)~="number" or type(e.token)~="string" then return end
  local si,fi=e.surface_index,e.force_index
  local links=storage.rso_links and storage.rso_links[si]
  local k=key(e.x,e.y)
  local chunk=links and links[k]
  local link=chunk and chunk[e.token]
  if not link or link.x~=e.x or link.y~=e.y then return end
  chunk[e.token]=nil
  if not next(chunk) then links[k]=nil end
  local force=game.forces[fi]
  local surface=game.get_surface(si)
  if not (force and surface and M.info(surface) and force.valid) then return end
  for i,name in ipairs(templates) do
    if e.mine==name then
      local b=ledger.get(si,fi,true)
      b.archives=b.archives or {}
      link.tick=game.tick; b.archives[i]=link
      ledger.changed(b)
      force.print(L("archive-found",L("archive-"..i),report.gps(surface,link)))
      return
    end
  end
end
function M.subscribe()
  -- No game or storage access on load. The owner returns a local event number.
  local iface=remote.interfaces[RUINS]
  local id=iface and iface.get_mine_discovered_event and remote.call(RUINS,"get_mine_discovered_event")
  if type(id)~="number" or id<=0 or id%1~=0 then id=nil end
  if M.event and M.event~=id then script.on_event(M.event,nil) end
  M.event=id
  if id then script.on_event(id,discovered) end
end

function M.cleared(si,fi,site)
  local b=ledger.get(si,fi)
  local r=b and site.owner and b.rows[b.owners[site.owner]]
  if r and not r.stale and r.guard and r.x==site.x and r.y==site.y then
    r.cleared=game.tick; ledger.changed(b)
  end
end
local function guard_enabled(c)
  local map=c.surface.map_gen_settings
  return not map.no_enemies_mode and access.enabled(map,"enemy-base") and next(c.info.enemies or {})~=nil
end
local function responsible(c,row)
  local index=row.assignment and row.assignment.player
  local p=index and game.get_player(index)
  if p and p.valid and p.force==c.player.force then return p end
end
function M.detail(c,parent,row,w)
  local label=c.ui.label
  if row.guard then label(parent,L("guard-forecast"),w) end
  if row.nests then label(parent,L("nests",math.floor((game.tick-row.nests)/3600)),w) end
  if row.cleared then label(parent,L("cleared",math.floor((game.tick-row.cleared)/3600)),w) end
  if row.assignment then
    local p=responsible(c,row)
    label(parent,L("assigned",L("task-"..row.assignment.task),p and p.name or L("nobody")),w)
  end
end
local function valid_pair(a,b)
  return a and b and not a.stale and not b.stale and a.source=="survey" and b.source=="survey"
    and a.origin and b.origin and a.origin.unit and b.origin.unit and a.origin.unit~=b.origin.unit
end
local function direction(c,p)
  local r=c.view.radar
  if not (orders.own(c.player,r) and settings.global["rso-targeting"].value~="nearest") then return end
  local pos=r.position
  if p.x~=pos.x or p.y~=pos.y then return orders.sector(p.x-pos.x,p.y-pos.y) end
end
local function request_button(c,parent,d,caption)
  if not d then return end
  local r=c.view.radar
  local api=remote.interfaces[RADAR]
  if not (api and api.revision and api.direction and orders.own(c.player,r) and settings.global["rso-targeting"].value~="nearest") then return end
  local rev=remote.call(RADAR,"revision",c.player.index,r)
  if type(rev)~="number" or not orders.own(c.player,r) or not parent.valid then return end
  c.view.order_revision=rev
  c.ui.button(parent,"direction",L("order",caption,L("dir-"..d)),d,true,L("paid"))
  return true
end
M.request_button=request_button
function M.pair(c,parent)
  local a,b=c.first,c.second
  if not valid_pair(a,b) then return end
  c.ui.label(parent,L("pair-hint",report.distance(a,b)),c.width)
  c.ui.button(parent,"meeting",L("meeting"))
end
local function crossing(c,parent,a,b)
  -- A bounded observation transect, not a pathfinder or a hidden deposit query.
  local n=math.min(64, math.max(1,math.ceil(report.distance(a,b)/32)))
  local unknown=0
  for i=1,n do
    local t=(i-0.5)/n
    local p={math.floor((a.x+(b.x-a.x)*t)/32),math.floor((a.y+(b.y-a.y)*t)/32)}
    if not c.player.force.is_chunk_charted(c.surface,p) then unknown=unknown+1 end
  end
  c.ui.label(parent,L("gap",a.id,b.id,report.distance(a,b),unknown,n),c.width)
  c.ui.label(parent,L("pair-needs",report.needs(a),report.needs(b)),c.width)
  if not request_button(c,parent,direction(c,{x=(a.x+b.x)/2,y=(a.y+b.y)/2}),L("check-gap")) then
    c.ui.label(parent,L("use-radar"),c.width)
  end
end
function M.draw(c,parent)
  local v,b,u=c.view,c.book,c.ui
  local row,other=b.rows[v.first],b.rows[v.second]
  if valid_pair(row,other) then crossing(c,parent,row,other) else u.label(parent,L("choose-pair"),c.width) end
  if row then
    u.label(parent,L("target",row.id,report.label(row.name),report.gps(c.surface,row)),c.width)
    if not row.stale then
      local f=u.line(parent)
      for _,k in ipairs({"edge","supply","guard","reserve"}) do
        if k~="guard" or guard_enabled(c) then u.button(f,"task",L("task-"..k),k) end
      end
    end
    if row.assignment then
      local p=responsible(c,row)
      u.label(parent,L("assigned",L("task-"..row.assignment.task),p and p.name or L("nobody")),c.width)
      local f=u.line(parent)
      if not row.stale then u.button(f,"volunteer",L(p==c.player and "withdraw" or "volunteer"),row.id,not p or p==c.player) end
      u.button(f,"complete",L("complete"),row.id,p==nil or p==c.player,L("no-credit"))
    end
  end
  for _,id in ipairs(b.ids) do
    local r=b.rows[id]
    if r.assignment and r~=row then u.button(parent,"task-show",L("other-task",id,L("task-"..r.assignment.task)),id) end
  end
  u.label(parent,L("archive"),c.width).style.font="default-bold"
  if not b.archives then u.label(parent,L("no-archives"),c.width) end
  for i=1,#templates do
    local a=b.archives and b.archives[i]
    if a then
      u.label(parent,L("archive-entry",L("archive-"..i),report.gps(c.surface,a),math.floor((game.tick-a.tick)/3600)),c.width)
      u.label(parent,L("lead-"..i),c.width)
      if i==1 or i==4 then
        local d=a.direction
        u.label(parent,L("sample-dir",L("dir-"..d)),c.width)
        request_button(c,parent,d,L("sample"))
        if i==4 then
          local alt=(d+3)%8+1
          u.label(parent,L("sample-dir",L("dir-"..alt)),c.width)
          request_button(c,parent,alt,L("backup"))
        end
      elseif i==3 then u.button(parent,"archive-cut",L("test-cut"),i)
      elseif i==2 then u.button(parent,"tab",L("branch"),"branch") end
    end
  end
end
function M.handle(c,k,id)
  local v,b,p=c.view,c.book,c.player
  local row=b.rows[v.first]
  if k=="meeting" then v.tab="expeditions"; v.reset_scroll=true
  elseif k=="direction" then
    local api=remote.interfaces[RADAR]
    local ok=api and api.direction and orders.own(p,v.radar) and remote.call(RADAR,"direction",p.index,v.radar,id,v.order_revision)
    if p.valid then p.print(L(ok and "ordered" or "use-radar")) end
  elseif k=="task-show" and b.rows[id] then v.first=id
  elseif k=="task" and row and not row.stale and (id~="guard" or guard_enabled(c)) then
    local who=responsible(c,row)
    if who and who~=p then p.print(L("occupied"))
    elseif ledger.pin(b,row,true) then row.assignment={task=id,player=who and who.index}; ledger.changed(b)
    else p.print(L("pins-full")) end
  elseif k=="volunteer" and row and row.id==id and row.assignment then
    local who=responsible(c,row)
    if who==p then row.assignment.player=nil elseif not who then row.assignment.player=p.index end
    ledger.changed(b)
  elseif k=="complete" and row and row.id==id and row.assignment then
    local who=responsible(c,row)
    if not who or who==p then row.assignment=nil; ledger.changed(b) end
  else return false end
  return true
end
function M.setup(info,journal) M.info=info; journal.panel("expeditions",M) end
return M
