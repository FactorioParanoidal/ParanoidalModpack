-- Team field album. Two live scenes per type, plus the original source
-- chest on the yard slip. Never keep inventory slots or stacks.
local scenes = require("scripts.field-scenes")
local overlaps_chunk = require("ruins.lib").overlaps_chunk
local victory = require("legendary.victory")
local A = {}
local PAGE, COPIES = 4, 2
local function msg(key, ...) return { "pd-album." .. key, ... } end
local function book(force) return storage.ruin_album and storage.ruin_album[force.index] end
local function messages() return settings.global["pd-ruins-discovery-messages"].value end
local function nearby(s, surface, p)
  local reach = s.half+4
  return surface == s.surface and math.abs(p.x-s.x) <= reach and math.abs(p.y-s.y) <= reach
end

local chapter, total = {}, 0
for _, row in ipairs(scenes.chapters) do
  for _, id in ipairs(row.cards) do chapter[id], total = row, total+1 end
end
local function count(seen, row)
  local n = 0
  for _, id in ipairs(row.cards) do if seen[id] then n = n+1 end end
  return n
end
local function line(id, value)
  if value == "label" then return msg("label", msg("entry-" .. id)) end
  return msg("entry-" .. id .. (value == true and "" or "-" .. value))
end
-- The same links read forwards as advice and backwards as marginalia.
-- Use the original team receipt rather than watching wins or awarding them
-- again. Either half may be found first, including on an existing save.
local lessons = {
  flock="drones", sunwell="film", crypt="stones", gates="ash", terminus="race",
  searchlight="home", cemetery="ration", stormwire="line", orrery="case2",
}
local function answered(b, force, home)
  local id = lessons[home.kind]
  if id and b.seen[id] and victory.won_at(home,force.index,storage.legend.sites) then return id end
end
local function reverses(b, force)
  local out, sites = {}, storage.legend and storage.legend.sites or {}
  local waiting = b.yard and not b.scales and not b.trade
  for _, home in pairs(sites) do
    local id = answered(b,force,home)
    if id then out[id] = home.kind end
    -- Only a known natural Bazaar can give a lead, never a showcase or
    -- a hall already won without this team. A receipt is not a delivery.
    if waiting and home.kind == "bazaar" and home.portal and not home.forced
      and home.found and home.found[force.index] then
      if home.state == "dormant" and not home.unavailable then out.yard = "yard-bazaar"
      elseif not out.yard and victory.won_at(home,force.index,sites) then out.yard = "back-bazaar" end
    end
  end
  return out
end

-- A loose inspection slip, not a new requirement for finishing an old
-- chapter. The three observations can arrive in any order, even by merger.
local function ensure(force)
  local b = book(force)
  if b then return b end
  storage.ruin_album = storage.ruin_album or {}
  b = { seen={}, live={} }
  storage.ruin_album[force.index] = b
  return b
end

local function yard_source(card, force)
  local box = card and card.source
  if not box then return end
  if box.valid and box.surface_index == card.surface and (box.force == force or box.force == game.forces.neutral)
    and box.position.x == card.at.x and box.position.y == card.at.y then return box end
  card.source = nil
end

local function yard_result(b, force)
  if b.trade then return msg("yard-stamp",b.trade.spent,b.trade.made) end
  if b.scales then return msg(yard_source(b.yard,force) and "yard-route" or "yard-bench") end
end

function A.reply(force, home)
  local b = book(force)
  if b and answered(b,force,home) then return msg("back-" .. home.kind) end
  if b and b.yard and home.kind == "bazaar" and victory.won_at(home,force.index,storage.legend.sites) then
    return yard_result(b,force) or msg("back-bazaar")
  end
end

local function yard_page(b, force, back)
  local proto = prototypes.item[b.yard.item]
  local note = msg("yard-entry", proto and proto.localised_name or b.yard.item)
  local result = yard_result(b,force)
  if not result then
    local clue = (back or reverses(b,force)).yard
    if clue then result = msg(clue) end
  end
  return result and {"",note,"\n",result} or note
end

-- Called after a positive insertion of this relic, not when a team wins,
-- when other cargo fits or when the manifest runs out.
function A.received_scales(force)
  local b = ensure(force)
  if b.scales then return end
  b.scales = true
  if b.yard and not b.trade and messages() then force.print(yard_result(b,force)) end
end

function A.exchanged(force, content, spent, made)
  if content.name ~= scenes.REJECT.name or content.quality ~= scenes.REJECT.quality or made <= 0 then return end
  local b = ensure(force)
  if b.trade then return end
  b.trade = { spent=spent, made=made }
  if b.yard then
    b.yard.source = nil
    if messages() then force.print(yard_result(b,force)) end
  end
end

local function record(b, s, player, id, variant, show)
  if id == "yard" then
    local source = s.refs.source
    b.yard = { name=s.name, x=s.x, y=s.y, half=s.half, surface=s.surface, at=source.position,
      item=scenes.REJECT.name, quality=scenes.REJECT.quality }
    if not b.trade then b.yard.source = source end
    if show then
      scenes.develop(s,player.force,id)
      player.force.print(yard_page(b,player.force),{sound=defines.print_sound.never})
    end
    return
  end
  if b.seen[id] then
    if show and s.encore then
      local detail = s.cut and msg("cut-" .. s.cut) or line(id,variant or true)
      player.print(msg("again",detail),{sound=defines.print_sound.never})
    end
    return
  end
  b.seen[id] = variant or true
  if show then
    local row = chapter[id]
    local n = count(b.seen, row)
    scenes.develop(s, player.force, id, n == #row.cards and row.name)
    player.print(msg("found", msg("title-" .. row.name), n, #row.cards, line(id, b.seen[id])),
      { sound = defines.print_sound.never })
    if n == #row.cards then player.force.print(msg("end-" .. row.name)) end
  end
end

local function pending(s, b, force)
  return not (s.name == scenes.YARD and b.yard) and scenes.pending(s,b.seen,force)
end

-- Only the discovery handoff can add an entry. Moved/claimed foreign bodies,
-- replacements and already read labels never re-arm a page. Newest last.
local function prune(b, force)
  local kept = {}
  for i = #b.live, 1, -1 do
    local s = b.live[i]
    if (kept[s.name] or 0) >= COPIES or not pending(s,b,force) then
      table.remove(b.live, i)
    else kept[s.name] = (kept[s.name] or 0)+1 end
  end
end

-- A real, reachable box belonging to this site, not a GUI opened through
-- the remote controller or a replacement placed at the same coordinates.
local function inspect(p, b, s, entity, show)
  local key
  for id, original in pairs(s.refs) do
    if entity == original then key = id; break end
  end
  if not key or p.controller_type ~= defines.controllers.character or entity.type ~= "container"
    or p.surface_index ~= s.surface or p.physical_surface_index ~= s.surface then return end
  local box, at = entity.position, p.physical_position
  if (box.x-at.x)^2 + (box.y-at.y)^2 > 64 or not p.can_reach_entity(entity) then return end
  if s.resting and key == "reel" then
    -- Freeze the cut at the box, not by scanning halls on every frame.
    local back = reverses(b,p.force)
    s.cut = back.drones and (back.film and "both" or "flock") or back.film and "sun" or nil
  end
  local id, variant = scenes.open(s,key,p,show)
  if id then
    record(b,s,p,id,variant,show)
    prune(b,p.force)
  end
  return true
end

function A.discover(player, ruin, show)
  local refs = ruin.work.album
  if not refs then return end
  local f = player.force
  local s = { name=ruin.name, x=ruin.x, y=ruin.y, half=ruin.half, surface=ruin.surface, refs=refs, found=game.tick }
  if not pending(s,book(f) or {seen={}},f) then return end
  local b = ensure(f)
  s.baseline = refs.machine and refs.machine.products_finished or ruin.work.yard_pipes
  b.live[#b.live+1] = s
  prune(b,f)
  if show then scenes.show(s,f) end
  -- A fast arrival can open a box before the 120-tick discovery pass.
  -- Check only that still-open GUI, once; never poll what players open.
  if not scenes.observed(s) and player.opened_gui_type == defines.gui_type.entity then
    inspect(player,b,s,player.opened,show)
  end
end

function A.opened(event)
  local entity = event.entity
  if not storage.ruin_album or event.gui_type ~= defines.gui_type.entity
    or not (entity and entity.valid and entity.type == "container") then return end
  local p = game.get_player(event.player_index)
  local b = p and book(p.force)
  if not (b and b.live[1] and p.character and p.character.valid and p.controller_type == defines.controllers.character) then return end
  local surface, box = entity.surface_index, entity.position
  if p.physical_surface_index ~= surface then return end
  for i = #b.live, 1, -1 do
    local s = b.live[i]
    if nearby(s,surface,box) and not scenes.observed(s) and pending(s,b,p.force)
      and inspect(p,b,s,entity,messages()) then return end
  end
end

-- Piggyback on the existing physical discovery cadence, not on movement.
-- Outside an active footprint this touches only numbers, never inventories.
function A.observe(player, surface, at, show, period)
  local b = book(player.force)
  if not (b and b.live[1] and player.controller_type == defines.controllers.character) then return end
  for i = #b.live, 1, -1 do
    local s = b.live[i]
    if nearby(s,surface,at) and scenes.observed(s) then
      if pending(s,b,player.force) then
        local id, variant = scenes.sample(s,player,show,period)
        if id then
          record(b,s,player,id,variant,show)
          if not scenes.rearm(s) then table.remove(b.live,i) end
        end
      else table.remove(b.live,i) end
    end
  end
end

local function overlaps(s, chunks)
  if not chunks then return true end
  for _, pos in pairs(chunks) do
    if overlaps_chunk(s,pos) then return true end
  end
  return false
end
function A.discard(surface, chunks)
  for _, b in pairs(storage.ruin_album or {}) do
    local card = b.yard
    if card and card.source and card.surface == surface and overlaps(card,chunks) then card.source = nil end
    for i = #b.live, 1, -1 do
      local s = b.live[i]
      if s.surface == surface and overlaps(s,chunks) then table.remove(b.live,i) end
    end
  end
end

function A.merge(source, force)
  local all = storage.ruin_album
  local old = all and all[source]
  if not old then return end
  local b = book(force) or { seen={}, live={} }
  for id, value in pairs(old.seen) do b.seen[id] = b.seen[id] or value end
  b.scales, b.trade = b.scales or old.scales, b.trade or old.trade
  if not b.yard or not yard_source(b.yard,force) and yard_source(old.yard,force) then b.yard = old.yard end
  if b.yard and b.trade then b.yard.source = nil end
  for _, s in ipairs(old.live) do b.live[#b.live+1] = s end
  table.sort(b.live, function(a,c)
    if a.found ~= c.found then return a.found < c.found end
    if a.surface ~= c.surface then return a.surface < c.surface end
    if a.x ~= c.x then return a.x < c.x end
    return a.y < c.y
  end)
  prune(b,force)
  all[source], all[force.index] = nil, b
end

-- Advice never tunes a locator or changes admission or loot.
function A.lesson(force, kind)
  local b = book(force)
  if b and (b.seen[lessons[kind]] or kind == "bazaar" and b.yard) then return msg("lesson-" .. kind) end
end

function A.brief(p)
  local b = book(p.force)
  if b and (b.yard or b.live[1] or next(b.seen)) then
    local brief = msg("brief", table_size(b.seen), total)
    p.print(b.yard and {"",brief," · ",msg("yard-title")} or brief)
  end
end

local function lead(s)
  local surface = game.get_surface(s.surface)
  if not surface then return end
  local hint, at
  if s.source then hint, at = msg("yard-return"), s.at
  else hint, at = scenes.guide(s) end
  local gps = string.format("[gps=%d,%d,%s]", math.floor(at.x), math.floor(at.y), surface.name)
  return msg("lead", {"pd-ruin-name." .. s.name}, gps, hint)
end
function A.report(p, page, leads)
  local b, rows = book(p.force), {}
  if b and leads then
    prune(b,p.force)
    if b.scales and not b.trade and yard_source(b.yard,p.force) then rows[1] = b.yard end
    -- Keep optional replays behind actual unfinished field work.
    for pass = 1, 2 do
      for i = #b.live, 1, -1 do
        local s = b.live[i]
        if (s.resting and 2 or 1) == pass then rows[#rows+1] = s end
      end
    end
  elseif b then
    local back = reverses(b,p.force)
    if b.yard then rows[1] = yard_page(b,p.force,back) end
    for _, row in ipairs(scenes.chapters) do
      local n = count(b.seen,row)
      for _, id in ipairs(row.cards) do
        if b.seen[id] then
          local detail = line(id,b.seen[id])
          if back[id] then detail = msg("reverse",detail,msg("back-" .. back[id])) end
          rows[#rows+1] = msg("row", msg("title-"..row.name), n, #row.cards, detail)
        end
      end
      if n == #row.cards then rows[#rows+1] = msg("end-"..row.name) end
    end
  end
  if #rows == 0 then p.print(msg(leads and "no-leads" or "empty")); return end
  local pages = math.ceil(#rows/PAGE)
  page = math.max(1,math.min(page,pages))
  p.print(msg(leads and "leads" or "page", page, pages))
  for i = (page-1)*PAGE+1,math.min(page*PAGE,#rows) do
    local text = rows[i]
    if leads then text = lead(text) end
    if text then p.print(text) end
  end
end
return A
