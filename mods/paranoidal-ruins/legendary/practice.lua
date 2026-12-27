-- One rehearsal on the existing floor, never another site. Only the monument
-- has a receipt, watches, real switches and an entry in the spatial index.
local K = require("legendary.kit")
local C = require("legendary.config")
local plan = require("legendary.plan")
local kinds = require("legendary.kinds")
local victory = require("legendary.victory")
local echo = require("legendary.halls.echo")
local P = {}
local function msg(key, ...) return {"pd-practice."..key, ...} end

-- Explicit opt-in. Only the projection-only series can reconstruct a fresh
-- practice variant for an old mural whose original setup was discarded.
local rules = {
  fold =       {score="moves",  variant=true},
  loom =       {score="moves",  variant=true},
  orrery =     {score="misses", variant=true},
  abyss =      {score="pings",  variant=true},
  flock =      {score="time",   variant=true},
  stormwire =  {score="swaps",  variant=true},
  breath =     {score="misses", variant=true},
  terminus =   {score="hits",   variant=true},
  sunwell =    {score="misses", variant=true},
  mirrors =    {score="turns"},
  minesweeper ={score="mines"},
  searchlight ={score="alarms"},
  crypt =      {score="errors"},
  forge =      {score="errors"},
}
local VERSION = 1

-- Only plain, acyclic layout data, captured BEFORE built adds LuaObjects.
local function copy(t)
  local result = {}
  for k,v in pairs(t) do result[k] = type(v)=="table" and copy(v) or v end
  return result
end

function P.capture(room)
  if not (room.parent and not room.forced and rules[room.kind]) then return end
  local d = room.data
  -- A queued pre-rework plan may not have the topology or the marked props.
  if room.kind == "minesweeper" and not (d.trail and d.crossing) then return end
  if room.kind == "searchlight" and not d.checked_yard then return end
  if room.kind == "crypt" then
    for _, clue in ipairs(d.clues) do if not clue.tracked then return end end
  end
  local key = rules[room.kind].score
  if room.kind == "forge" or key == "hits" then key = "misses" end
  if key == "moves" or key == "turns" or key == "misses" or key == "errors" then d[key] = d[key] or 0 end
  room.exercise = {version=VERSION, initial=copy(d), positions=copy(room.lever_pos or {})}
end

local function score(s)
  local d = s.data
  if s.kind == "flock" then return s.clock end
  if s.kind == "abyss" then return d.count end
  if s.kind == "minesweeper" then
    local n = 0
    for _ in pairs(d.boom) do n = n+1 end
    return n
  end
  if s.kind == "terminus" or s.kind == "forge" then return d.misses end
  return d[rules[s.kind].score]
end

function P.first(room)
  if room.exercise and room.exercise.version == VERSION and rules[room.kind] then
    room.exercise.first = score(room)
  end
end

local function metric(room, value)
  local key = rules[room.kind].score
  return msg(key, key == "time" and K.clock(value) or value)
end

function P.summary(room)
  local ex = room.exercise
  if not (ex and ex.version == VERSION and rules[room.kind]) then return end
  local first = ex.first and msg("first",metric(room,ex.first)) or msg("variant")
  if ex.best then return {"",first," · ",msg("best",metric(room,ex.best))} end
  return first
end

function P.supported(room)
  if not (room and room.parent and room.state == "solved") then return false end
  if room.kind == "frozen" then return room.echo_chamber == true end
  local rule = rules[room.kind]
  if not rule or room.forced then return false end
  if room.exercise then return room.exercise.version == VERSION end
  return rule.variant and type(room.seed)=="number" or false
end

local function entrance(room)
  local home = storage.legend.sites[room.parent]
  if home and home.portal and home.room == room.id and home.state == "solved" and not home.unavailable then return home end
end

local function eligible(room,p)
  local home = entrance(room)
  return home and (room.echo_chamber or victory.won_at(home,p.force.index,storage.legend.sites))
end

local function at_start(room,p)
  if room.echo_chamber then return echo.at_ring(p) end
  return K.dist(p.physical_position,{x=0.5,y=room.half+5.5}) <= 4.5
end

local function join(run,p)
  run.members[p.index] = {player=p, body=p.character, force=p.force.index}
end

local function same_body(m,p)
  return m and m.player == p and m.body.valid and m.body == p.character and m.force == p.force.index
end

local function member(run,p)
  local m = run.members[p.index]
  return same_body(m,p) and not m.paused and p.connected and p.physical_surface_index == run.surface
end

-- Only a disconnected member still in the same body can resume on the
-- course. Returning via the entrance requires opting in at the ring again.
local function paused_here(room,p)
  local m = room.echo_chamber and room.run and room.run.members[p.index]
  return m and m.paused and same_body(m,p)
end

function P.active(room,p) return room.run and member(room.run,p) end

local function filter(run, players)
  local present = {}
  for _, row in ipairs(players) do
    if member(run,row.player) and not row.vehicle then present[#present+1] = row end
  end
  return present
end

-- Allow-list, not a proxy to every future effect. A puzzle may draw and
-- measure a hit; it cannot inflict damage, queue a lever or reach settlement.
local kit = {}
for _, key in ipairs({"abs","rel","inside","dist","now","ticks","clock","keep","line","circle",
    "light","cone","cone_vertices","ground_text","text","float","get","list"}) do kit[key]=K[key] end
local function ignore() end
kit.feat, kit.fact, kit.relever, kit.destroy_list = ignore, ignore, ignore, ignore
kit.sound, kit.damage, kit.stick, kit.effect = ignore, ignore, ignore, ignore
function kit.players(run) return filter(run,K.players(run)) end
function kit.say(run,text)
  for _, row in ipairs(kit.players(run)) do row.player.print(text) end
end
function kit.solve(run,p) run.finished = p or true end
function kit.commit_finish(run,p) run.finisher = p end
function kit.station(view,status,action,caption,tooltip)
  view.status,view.action,view.caption,view.tip = status,action,caption,tooltip
end

local function instance(room)
  return {training=true, replaying=true, state="practice", surface=room.surface, parent=room.parent,
    kind=room.kind, half=room.half, seed=room.seed, x=room.x, y=room.y, clock=0, members={},
    serial=(room.attempt_no or 0)+1, data={}, lever_pos={}}
end

local function hide_mural(room,run)
  run.hidden = {}
  for i=room.mural_from or 1,#(room.renders or {}) do
    local o = room.renders[i]
    if o.valid and o.visible then
      run.hidden[#run.hidden+1] = o
      o.visible = false
    end
  end
end

-- Existing Echo replays used the site's clock/data/render list in place.
-- Move the running take, not its contents, and never reconstruct a receipt.
function P.adopt(room)
  if not (room.echo_chamber and room.state=="solved" and room.replaying and not room.run) then return end
  local run = instance(room)
  run.data,run.clock,run.renders = room.data,room.clock,room.renders
  run.lists = {}
  for _, key in ipairs({"lock-1","lock-2"}) do
    if room.lists then run.lists[key],room.lists[key] = room.lists[key],nil end
  end
  room.data,room.renders,room.mural_from = {},nil,1
  room.run,room.replaying,room.attempt_no = run,run.serial,run.serial
  echo.mural(room)
  hide_mural(room,run)
  if not entrance(room) then P.lost(room); return end
  for _, row in ipairs(K.players(room)) do join(run,row.player) end
  storage.legend.awake[room.id] = game.tick+C.AWAKE_TICKS
end

local function cleanup(room,run)
  local kind = kinds.for_site(room)
  if room.echo_chamber then echo.cancel(run) end
  if kind.lost then kind.lost(run,kit) end
  K.clear_renders(run)
  -- The entrance may have disappeared while its hall is still intact.
  for _, o in ipairs(run.hidden) do if o.valid then o.visible = true end end
  storage.legend.awake[room.id] = nil
  room.replaying,room.run = nil,nil
end

function P.lost(room)
  if room.run then cleanup(room,room.run) end
end

local function settle(room,run)
  if not run.finished or room.run ~= run then return end
  if room.echo_chamber then
    local p, ticks = run.finished, run.elapsed
    local faster = not room.record or ticks < room.record.ticks
    if faster then room.record = {ticks=ticks,name=p.name~="" and p.name or {"pd-echo.engineer"}} end
    kit.say(run,{faster and "pd-echo.faster" or "pd-echo.time",K.clock(ticks)})
  else
    local ex, value = room.exercise, score(run)
    if not ex.best or value < ex.best then ex.best = value end
    kit.say(run,msg("done",metric(room,value),metric(room,ex.best)))
  end
  cleanup(room,run)
end

local function old_variant(room,kind,run)
  -- This plan is never built. Recompute just once under the current rules,
  -- keeping its own starting state rather than guessing an old first score.
  local layout = plan.new(room.half,room.seed,function(name)
    local e = prototypes.entity[name]
    if e then return math.max(1,e.tile_width),math.max(1,e.tile_height) end
    return 1,1
  end)
  kind.layout(layout,run,kit)
  if layout.missing_control then return end
  local positions = {}
  for _, e in ipairs(layout.entities) do
    if e.name=="pd-legend-lever" and e.key then positions[e.key]={e.x,e.y} end
  end
  return {initial=run.data, positions=positions, version=VERSION, variant=true}
end

local function owner(run,p) return not run.owner or not run.owner.valid or run.owner == p end
local function available(key,d)
  if key:sub(1,7)=="tablet-" then return false end
  if key=="magnetometer" then return not d.magnet_ready end
  if key=="seal" then return not (d.open or d.reseal) end
  if key:sub(1,5)=="dial-" then return not d.open end
  if key:sub(1,8)=="breaker-" then return d.breakers[tonumber(key:sub(9))] ~= nil end
  return not d.striking
end

local function nearest(run,p)
  local closest, dist
  for key, pos in pairs(run.lever_pos) do
    local dx, dy = pos[1]-p.physical_position.x, pos[2]-p.physical_position.y
    local r = dx*dx+dy*dy
    if r<=16 and available(key,run.data) and (not dist or r<dist or r==dist and key<closest) then
      closest,dist = key,r
    end
  end
  return closest
end

local function start(room,p,previous)
  local kind,run = kinds.for_site(room),instance(room)
  if room.echo_chamber then
    if not echo.rebuild(run,previous) then p.print({"pd-echo.occupied"}); return end
    -- Successful preflight and creation: the new list now owns old closed
    -- doors. A failed reset above cannot erase a tape, clock or contact.
    if previous then K.clear_renders(previous); run.hidden=previous.hidden end
  else
    local ex = room.exercise or old_variant(room,kind,run)
    if not ex then p.print(msg("visit")); return end
    room.exercise = ex
    run.data = copy(ex.initial)
    run.lever_pos = copy(ex.positions or room.lever_pos or {})
  end
  if not previous then hide_mural(room,run) end
  run.owner,run.starter = p,p.name~="" and p.name or {"pd-echo.engineer"}
  join(run,p)
  room.run,room.replaying,room.attempt_no = run,run.serial,run.serial
  storage.legend.awake[room.id] = game.tick+C.AWAKE_TICKS
  kind.built(run,kit)
  for key,pos in pairs(run.lever_pos) do
    if available(key,run.data) then K.circle(run,K.abs(run,pos[1],pos[2]),1.25,{0.46,0.93,1},nil,false,true) end
  end
  K.say(room,msg("started",run.starter))
end

function P.depart(room,id,disconnected)
  local run = room.run
  if not run then return end
  if room.echo_chamber and disconnected and run.members[id] then
    run.members[id].paused = true
    return
  end
  run.members[id] = nil
  if run.data.crossing then run.data.crossing[id] = nil end
  local kind = kinds.for_site(room)
  if kind.depart then kind.depart(run,id) end
end

function P.sleep(room)
  local run = room.run
  if not run then return end
  if room.echo_chamber then
    -- Freeze even a half-recorded walk. No absent contact can release the
    -- pin: Echo samples the actual participants again on tick and on click.
    for _, m in pairs(run.members) do m.paused = true end
    storage.legend.awake[room.id] = nil
  else cleanup(room,run) end
end

function P.tick(room,ctx)
  local run = room.run
  if not run then return end
  ctx.players = filter(run,ctx.players)
  if #ctx.players == 0 then P.sleep(room); return end
  ctx.tick = run.clock
  run.clock = run.clock + C.TICK_INTERVAL
  local kind = kinds.for_site(room)
  if kind.tick then kind.tick(run,ctx,kit) end
  -- A rehearsal owns even short-lived hints. Bound retained expired handles
  -- without scanning all the permanent artwork on every hall tick.
  local list = run.renders
  if list and #list >= (run.trim_at or 128) then
    local live = 0
    for _, o in ipairs(list) do
      if o.valid then live = live+1; list[live] = o end
    end
    for i=#list,live+1,-1 do list[i] = nil end
    run.trim_at = live+128
  end
  settle(room,run)
end

function P.step(room,row)
  local run = room.run
  if not (run and member(run,row.player)) or row.vehicle then return end
  local kind = kinds.for_site(room)
  if kind.step then kind.step(run,row,kit); settle(room,run) end
end

-- All GUI verbs, including start, carry the attempt number. No mining or
-- destruction event on a surviving first-run lever becomes a training input.
function P.action(room,p,command)
  local serial,action = command:match("^run:(%d+):(.+)$")
  if tonumber(serial) ~= (room.attempt_no or 0) or not P.supported(room)
      or p.physical_surface_index ~= room.surface or not eligible(room,p) then return end
  local run = room.run
  if not run then
    if not room.replaying and action=="start" and at_start(room,p) then start(room,p) end
    return
  end
  if action=="join" then
    local resume = paused_here(room,p)
    if not member(run,p) and (resume or at_start(room,p)) then
      -- Never splice a trip through another surface into a recorded walk.
      -- A live take may continue in place, never as another body or player.
      if room.echo_chamber and not resume then run.data.takes[p.index] = nil end
      join(run,p)
      if not run.owner or not run.owner.valid then run.owner,run.starter = p,p.name end
      storage.legend.awake[room.id] = game.tick+C.AWAKE_TICKS
    end
    return
  end
  if not member(run,p) then return end
  if action=="cancel" or action=="restart" then
    if not owner(run,p) or not at_start(room,p) then return end
    for _, row in ipairs(kit.players(run)) do
      if not at_start(room,row.player) then p.print(msg("partner")); return end
    end
    if action=="restart" then
      if room.echo_chamber then start(room,p,run) end
      return
    end
    if room.echo_chamber and not echo.empty(run) then p.print({"pd-echo.occupied"}); return end
    cleanup(room,run)
    K.say(room,msg("cancelled"))
    return
  end
  local kind = kinds.for_site(room)
  local key = action:match("^use:(.+)$")
  if key then
    if kind.lever and key==nearest(run,p) then kind.lever(run,key,p,nil,kit) end
  elseif kind.action then kind.action(run,p,action,kit) end
  settle(room,run)
end

function P.note(room,p,compact)
  if not (P.supported(room) and eligible(room,p)) then return msg("visit") end
  local info = room.echo_chamber and msg("echo") or msg("goal-"..room.kind)
  if not room.echo_chamber then
    if not room.exercise then info={"",msg("variant"),"\n",info} end
    if not compact then
      info={"",info,"\n",msg("safe")}
      if kinds.for_site(room).lever then info[#info+1]={"","\n",msg("controls")} end
    end
  end
  if room.run then info={"",msg("leader",room.run.starter or {"pd-echo.engineer"}),"\n",info} end
  return info
end

local digits = {"I","II","III","IV"}
local function switch_label(run,key)
  if key == "reset" then return {"pd-afterglow.fold-reset"} end
  if key == "seal" or key == "magnetometer" then return msg("use-"..key) end
  if run.kind == "mirrors" then return msg("use-mirror") end
  local n = tonumber(key:match("(%d+)$"))
  if run.kind == "loom" then return msg(key:sub(1,1)=="r" and "row" or "column",n) end
  if run.kind == "stormwire" then return msg("use",run.data.numbers[n]) end
  if run.kind == "forge" then return msg("use",({"A","B","C"})[n]) end
  if run.kind == "crypt" then return digits[n].."  +1" end
  return msg("use",run.kind == "searchlight" and digits[n] or key)
end

local function extra(flow,name,caption,action,tip)
  local button = flow[name]
  if not action then if button then button.visible=false end; return end
  button = button or flow.add{type="button",name=name}
  button.visible,button.caption,button.tooltip = true,caption,tip or ""
  button.tags = {pd_expedition="act:"..action}
end

function P.hud(room,p,flow,wide)
  local run = room.run
  local prefix = "run:"..(room.attempt_no or 0)..":"
  local ready = at_start(room,p)
  local hint,action,caption,tip,second,other,cancel
  if not eligible(room,p) then
    hint = run and msg("leader",run.starter or {"pd-echo.engineer"}) or nil
  elseif not run or not member(run,p) then
    tip = P.note(room,p)
    hint = run and msg("leader",run.starter or {"pd-echo.engineer"})
      or ready and msg("no-loot") or msg(room.echo_chamber and "ring" or "porch")
    if ready or paused_here(room,p) then
      action = run and "join" or "start"
      caption = msg(run and "continue" or "start")
    end
  else
    local kind, view = kinds.for_site(room), {}
    if kind.hud then kind.hud(run,p,view,kit) end
    hint,action,caption,tip = view.status,view.action,view.caption,view.tip
    local key = kind.lever and nearest(run,p)
    if key then
      second,other = action,caption
      action,caption = "use:"..key, switch_label(run,key)
    end
    if ready and owner(run,p) then
      if room.echo_chamber then action,caption = "restart",msg("restart") end
      cancel = true
    end
    tip = {"",tip or "","\n",P.note(room,p)}
    if not room.echo_chamber then hint={"",hint or ""," · ",metric(room,score(run))} end
  end
  K.station(flow,hint,action and prefix..action,caption,tip)
  extra(flow,"other",other,second and prefix..second,tip)
  extra(flow,"cancel",msg("cancel"),cancel and (wide or not room.echo_chamber) and prefix.."cancel",msg("cancel-tip"))
end

return P
