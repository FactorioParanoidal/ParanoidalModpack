-- The entrance never grabs focus. A nearby player may inspect the monument or
-- commit the selected loads. Navigation and expedition state have separate owners.
local S = require("legendary.site")
local E = require("legendary.expedition")
local K = require("legendary.kit")
local cargo = require("legendary.cargo")
local victory = require("legendary.victory")
local relics = require("legendary.relics")
local service = require("legendary.relic-log")
local kinds = require("legendary.kinds")
local notes = require("scripts.field-notes")
local album = require("scripts.album")
local afterglow = require("legendary.afterglow")
local practice = require("legendary.practice")
local G = {}
local WINDOW, BAR = "pd_expedition_briefing", "pd_expedition_bar"
local function msg(key, ...) return { "pd-expedition." .. key, ... } end

local function button(parent, caption, action, style)
  return parent.add({ type = "button", caption = caption, style = style or "button",
    tags = { pd_expedition = action } })
end

local function label(parent, caption, width, style)
  local el = parent.add({ type = "label", caption = caption, style = style or "label" })
  el.style.single_line = false
  el.style.maximal_width = width
  return el
end

local function close(p)
  local menus = storage.legend and storage.legend.menus
  if menus then menus[p.index] = nil end
  local f = p.gui.screen[WINDOW]
  if f then f.destroy() end
end

function G.closed(event)
  local el = event.element
  if el and el.valid and el.name == WINDOW then
    local p = game.get_player(event.player_index)
    if p and p.gui.screen[WINDOW] == el then close(p) end
  end
end

local function choices(body, offer, width)
  local quality = prototypes.quality[offer.quality]
  local picks = {}
  label(body, msg(cargo.required(offer) == 1 and "choose-one" or "choose",
    quality and quality.localised_name or offer.quality), width, "caption_label")
  for i, pack in ipairs(offer.packs) do
    local row = body.add({ type = "flow", direction = width < 375 and "vertical" or "horizontal" })
    row.style.vertical_align = "center"
    local pick = button(row, msg(cargo.categories[i]), "pack-" .. i)
    pick.style.width = 155
    pick.toggled = offer.picked[i]
    local summary = { "" }
    local tooltip = { "" }
    for _, stack in ipairs(pack) do
      local item = prototypes.item[stack.name]
      summary[#summary + 1] = (item and "[item=" .. stack.name .. "] " or "? ") .. stack.count .. "    "
      tooltip[#tooltip + 1] = { "", item and item.localised_name or stack.name, " × ", stack.count, "\n" }
    end
    label(row, summary, width < 375 and width or width - 170).tooltip = tooltip
    pick.tooltip = tooltip
    picks[i] = pick
  end
  return picks
end

local function stack_text(stack)
  local item = prototypes.item[stack.name]
  return { "", item and "[item=" .. stack.name .. "] " or "", item and item.localised_name or stack.name,
    " × ", stack.count }
end

local function item_list(stacks)
  local items = { "" }
  for i, stack in ipairs(stacks) do
    if i > 1 then items[#items + 1] = ", " end
    items[#items + 1] = stack_text(stack)
  end
  return items
end

local function quality_name(offer)
  local q = prototypes.quality[offer.quality]
  return q and q.localised_name or offer.quality
end

-- Before victory neither captions nor tooltips contain an item from the roll.
local function prospect(kind, finds)
  local tier = finds and finds.tier or kind.tier
  local text = { "", { "pd-salvage." .. tier }, "\n", { "pd-salvage." .. kind.name } }
  if finds and finds.depleted then text[#text + 1] = { "pd-salvage.depleted" } end
  return text
end

local function receipt_summary(finds)
  return { "pd-salvage.receipt", #finds.base, finds.earned }
end

local function find_details(body, finds, width)
  if not finds or not finds.earned or #finds.base + finds.earned == 0 then return end
  local line = label(body, { "pd-salvage.details", receipt_summary(finds) }, width, "caption_label")
  local function rows(title, stacks)
    local text = { "", { "pd-salvage." .. title } }
    for _, stack in ipairs(stacks) do
      text[#text + 1] = { "", "\n", stack_text(stack), " · ", quality_name(stack) }
    end
    return text
  end
  local tip = rows("found", finds.base)
  if finds.earned > 0 then tip = { "", tip, "\n", rows("extra", finds.bonus) } end
  line.tooltip = tip
end

-- Only the winning row is shown on the receipt. It is the original quote,
-- not an extra balance; the collect button still acts on the shared pending.
local function oil_labels(body, offer, width)
  local rows = offer.oil
  if rows.earned then
    if rows.earned == 1 then label(body, { "pd-oil.base" }, width)
    else label(body, { "pd-oil.earned", quality_name(offer), item_list(rows[rows.earned]) }, width) end
    return
  end
  label(body, { "pd-oil.terms" }, width, "caption_label")
  if #rows[2] == 0 then label(body, { "pd-oil.unavailable" }, width); return end
  label(body, { rows.reserve and "pd-oil.reserve" or "pd-oil.supply", quality_name(offer) }, width)
  for n = 2, 4 do label(body, { "pd-oil.tier", n, item_list(rows[n]) }, width) end
end

local function hammer_label(body, offer, width)
  local kit = offer.hammer
  local text
  if kit.earned == 0 then text = { "pd-legendary-hammer.base" }
  elseif kit.earned then
    text = { "pd-legendary-hammer.earned", kit.earned, quality_name(offer), item_list(kit.items) }
  elseif #kit.items == 0 then text = { "pd-legendary-hammer.unavailable" }
  else
    text = { kit.reserve and "pd-legendary-hammer.reserve" or "pd-legendary-hammer.supply",
      quality_name(offer), item_list(kit.items) }
  end
  label(body, text, width, "caption_label")
end

-- The picker owns only this label. Changing a pair must not rebuild the window,
-- lose the scroll position or ask the force for another offer.
local function show_kit(el, offer)
  local kit = cargo.recall(offer)
  if not kit then el.caption = msg("recall-pick"); return end
  if offer.recall_parts and not cargo.valid(offer) then el.caption = msg("recall-unavailable"); return end
  el.caption = msg(kit.reserve and "recall-reserve" or "recall-kit", quality_name(offer), item_list(kit.items))
end

local function kit_label(body, offer, width)
  label(body, msg("recall-rule"), width, "caption_label")
  local el = label(body, "", width)
  show_kit(el, offer)
  return el
end

local function active_controls(room)
  return room.state == "dormant" or room.state == "solved" and (practice.supported(room) or room.kind == "gates")
end

-- A legacy lake has no portal or manifest. Give a stranded player just the
-- rescue action; re-check the island and character on the actual click.
local function island(p)
  local site = S.site_at(p.physical_surface_index, p.physical_position, 0)
  if site and site.kind == "gates" and not site.parent and not site.portal and site.state == "solved"
      and kinds.by_name.gates.isolated(site, p.physical_position, K) then return site end
end

local function station(p, room, flow, width)
  if not (flow and flow.valid) then return end
  local kind = kinds.for_site(room)
  if kind.hud and active_controls(room) then
    if practice.supported(room) then practice.hud(room,p,flow,width)
    else kind.hud(room,p,flow,K) end
    if width and flow.hint then
      flow.hint.style.single_line = false
      flow.hint.style.maximal_width = width
    end
  elseif #flow.children > 0 then flow.clear() end
end

local function view(p, home, room, inside, offer)
  close(p)
  if not (home and home.portal) then return end
  local kind = kinds.for_site(home)
  local scale = p.display_scale
  local width = math.min(490, math.max(260, math.floor(p.display_resolution.width / scale) - 100))
  local height = math.max(100, math.min(555, math.floor(p.display_resolution.height / scale) - 170))
  local f = p.gui.screen.add({ type = "frame", name = WINDOW, direction = "vertical" })
  local header = f.add({ type = "flow", direction = "horizontal" })
  header.add({ type = "label", style = "frame_title", caption = S.caption(home), ignored_by_interaction = true })
  local drag = header.add({ type = "empty-widget", style = "draggable_space_header" })
  drag.style.horizontally_stretchable = true
  drag.drag_target = f
  header.add({ type = "sprite-button", sprite = "utility/close", style = "frame_action_button", tags = { pd_expedition = "close" } })
  local scroll = f.add({ type = "scroll-pane", horizontal_scroll_policy = "never" })
  scroll.style.maximal_height = height
  scroll.style.width = width + 40
  local body = scroll.add({ type = "flow", direction = "vertical" })
  body.style.vertical_spacing = 8
  -- A crowded or hidden top bar must not hide a mandatory puzzle action.
  local controls
  if inside and kind.hud then
    controls = body.add({ type = "flow", direction = "vertical" })
    station(p, room, controls, width)
  end
  if home.forced then label(body, msg("showcase"), width, "caption_label") end
  if room and room.committed then
    label(body, msg("closing"), width, "caption_label")
  elseif home.state == "dormant" or room and room.echo_chamber and room.replaying then
    label(body, kind.brief and kind.brief(room) or { "pd-expedition-goal." .. home.kind }, width, "caption_label")
    local lesson = not home.forced and notes.lesson(p.force, home.kind)
    if lesson then label(body, lesson, width) end
    if kind.lever then label(body, msg("levers"), width) end
    local anchor = relics.anchor_summary(p, room and room.surface)
    if anchor then label(body, anchor, width) end
  else
    if home.result then label(body, home.result, width, "caption_label") end
    local reply = album.reply(p.force, home)
    if reply then label(body, reply, width) end
  end
  if home.finder and home.finder ~= "" then label(body, msg("finder", home.finder), width) end
  local receipt = home.cargo and home or room
  if receipt and receipt.cargo and receipt.cargo.paid then
    local relic = cargo.relic_item(receipt.cargo)
    if inside and relic and room.data and room.data.relic ~= false and not room.replaying
        and victory.won_at(home, p.force.index, storage.legend.sites) then
      label(body, { "", relic.localised_name, " · ", service.guide(relic, p.force) }, width)
    end
    local kit = receipt.cargo.recall
    if kit then label(body, msg(kit.earned and "recall-earned" or "recall-assault"), width, "caption_label") end
    if receipt.cargo.oil then oil_labels(body, receipt.cargo, width) end
    if receipt.cargo.hammer then hammer_label(body, receipt.cargo, width) end
    local claim = cargo.can_claim(receipt, p)
    if claim or receipt.cargo.teams[p.force.index] then find_details(body, receipt.cargo.finds, width) end
    if claim then
      label(body, msg("on-hand"), width)
      for _, stack in ipairs(receipt.cargo.pending) do
        local q = prototypes.quality[stack.quality]
        local line = { "", stack_text(stack), " · ", q and q.localised_name or stack.quality }
        if not (prototypes.item[stack.name] and q) then line = msg("missing-stack", line) end
        label(body, line, width)
      end
      button(body, msg("collect"), "collect")
    else
      label(body, msg(cargo.owed(receipt) and "reserved" or "delivered"), width)
    end
  end
  local waiting = room and (room.state == "waiting" or room.state == "building")
  local action, ok, kit, picks
  if home.unavailable or (room and room.state == "lost") then
    label(body, msg("unavailable"), width)
  elseif room then
    if home.state == "dormant" and room.cargo then
      if room.cargo.finds then label(body, prospect(kind, room.cargo.finds), width) end
      if room.cargo.recall then kit_label(body, room.cargo, width) end
      if room.cargo.oil then oil_labels(body, room.cargo, width) end
      if room.cargo.hammer then hammer_label(body, room.cargo, width) end
    end
    if waiting then
      label(body, msg("assembling"), width)
    else
      if home.state == "solved" then
        local won = home.forced or victory.won_at(home, p.force.index, storage.legend.sites)
        label(body, msg(won and "solved" or "journal-visitor"), width, "caption_label")
      end
      if home.state == "ruined" then label(body, msg("ruined"), width, "caption_label") end
      if home.crew and home.crew ~= "" then label(body, msg("crew", home.crew), width) end
      if room.record then label(body, msg("record", K.clock(room.record.ticks), room.record.name), width) end
      if room.state == "solved" then
        local score = practice.summary(room)
        if score then label(body, score, width, "caption_label") end
        label(body, practice.note(room,p), width)
      end
      if room.cargo and room.cargo.picked and room.state == "dormant" then
        local picked = {}
        for i, enabled in ipairs(room.cargo.picked) do if enabled then picked[#picked + 1] = msg(cargo.categories[i]) end end
        label(body, picked[2] and msg("accepted", picked[1], picked[2]) or msg("accepted-one", picked[1]),
          width, "caption_label")
        -- A late entrant sees the exact sealed terms, not a fresh roll from
        -- their own force's research. Once paid, show only the balance above.
        if room.state == "dormant" and room.cargo.packs then
          for i, pack in ipairs(room.cargo.packs) do
            if room.cargo.picked[i] then
              label(body, { "", msg(cargo.categories[i]), " · ", quality_name(room.cargo), ": ", item_list(pack) }, width)
            end
          end
        end
      end
      if not inside then action = "enter" end
    end
  elseif home.state == "dormant" then
    offer = offer and offer.finds and offer or cargo.preview(home, kind, p.force)
    local relic = cargo.relic_item(offer)
    if relic then
      local count = offer.relic_count or (home.kind == "gates" and 4 or 1)
      label(body, msg("relic", relic.localised_name, count), width, "caption_label")
      label(body, service.guide(relic, p.force), width)
    else
      label(body, { "pd-hall.relic-missing" }, width, "caption_label")
    end
    picks = choices(body, offer, width)
    label(body, prospect(kind, offer.finds), width)
    if offer.recall_parts then kit = kit_label(body, offer, width) end
    if offer.oil then oil_labels(body, offer, width) end
    if offer.hammer then hammer_label(body, offer, width) end
    label(body, msg("contract"), width)
    action = "prepare"
  end
  if inside then action = "leave" end
  local buttons = f.add({ type = "flow", direction = "horizontal" })
  button(buttons, msg("close"), "close", "back_button")
  buttons.add({ type = "empty-widget" }).style.horizontally_stretchable = true
  buttons.style.horizontally_stretchable = true
  if action then
    ok = button(buttons, msg(action), action, "confirm_button")
    if action == "prepare" then ok.enabled = cargo.valid(offer) end
  end
  local L = storage.legend
  L.menus = L.menus or {}
  L.menus[p.index] = { home = home.id, offer = offer, waiting = waiting, state = home.state,
    room = room and room.id, inside = inside, force = p.force.index, ok = ok, kit = kit, picks = picks,
    revision = receipt and receipt.cargo and receipt.cargo.revision,
    controls = controls, width = width, replaying = room and room.replaying, committed = room and room.committed }
  f.auto_center = true
  p.opened = f
end

function G.open(p)
  if not (p.character and p.character.valid) then return end
  local home, room, inside = S.context(p)
  if not home or (not inside and home.state == "lost") then return end
  if not inside then S.discover(home, p) end
  view(p, home, room, inside)
  return true
end

local function remove_bar(p)
  local bar = p.gui.top[BAR]
  if bar then bar.destroy() end
end

local function refresh(p)
  local L = storage.legend
  local home, room, inside
  if p.character and p.character.valid then home, room, inside = S.context(p) end
  local menu = L.menus and L.menus[p.index]
  local receipt = home and home.cargo and home or room
  if menu then
    if not home or menu.home ~= home.id or menu.inside ~= inside or menu.force ~= p.force.index or not p.gui.screen[WINDOW] then close(p)
    elseif menu.offer and not menu.offer.finds or menu.state ~= home.state or menu.room ~= (room and room.id)
        or receipt and receipt.cargo and menu.revision ~= receipt.cargo.revision
        or room and (menu.replaying ~= room.replaying or menu.committed ~= room.committed)
        or menu.waiting and room and room.state ~= "waiting" and room.state ~= "building" then
      view(p, home, room, inside)
    elseif inside and menu.controls then
      station(p, room, menu.controls, menu.width)
    end
  end
  if not inside and not home then
    local lake = p.character and p.character.valid and island(p)
    local bar = p.gui.top[BAR]
    if not lake or bar and bar.tags.id ~= lake.id then remove_bar(p); bar = nil end
    if lake and not bar then
      bar = p.gui.top.add({ type = "flow", direction = "horizontal", name = BAR, tags = { id = lake.id } })
      button(bar, msg("shore"), "rescue")
    end
    return
  end
  local bar = p.gui.top[BAR]
  local id = inside and room.id or home.id
  if bar and bar.tags.id ~= id then remove_bar(p); bar = nil end
  if not bar then
    bar = p.gui.top.add({ type = "flow", direction = "horizontal", name = BAR, tags = { id = id } })
    bar.style.vertical_align = "center"
    if inside then button(bar, msg("leave"), "exit") end
    button(bar, inside and msg("brief") or msg("open"), "open")
    if inside then
      local station = bar.add({ type = "flow", name = "station", direction = "horizontal" })
      station.style.vertical_align = "center"
    end
  end
  local owed = receipt and cargo.can_claim(receipt, p)
  if owed and not bar.claim then
    bar.add({ type = "button", name = "claim", caption = msg("collect"), tags = { pd_expedition = "claim" } })
  elseif not owed and bar.claim then bar.claim.destroy() end
  if inside then station(p, room, bar.station) end
end

function G.update(tick)
  if tick % 30 ~= 0 or not storage.legend then return end
  for _, p in pairs(game.connected_players) do refresh(p) end
end

function G.changed(event)
  service.clear(event.player_index)
  local p = game.get_player(event.player_index)
  if p and storage.legend then
    if event.surface_index and event.surface_index ~= p.physical_surface_index then
      local old = E.room(event.surface_index)
      local kind = old and kinds.for_site(old)
      if old and old.run then practice.depart(old,p.index)
      elseif kind and kind.depart and old.data then kind.depart(old, p.index) end
    end
    local here = E.room(p.physical_surface_index)
    local disconnected = event.name == defines.events.on_player_left_game or not p.connected
    if here and here.run and (disconnected or not p.character or event.name == defines.events.on_player_died) then
      practice.depart(here,p.index,disconnected)
    end
    close(p)
    remove_bar(p)
    if p.connected and p.character and p.character.valid then refresh(p) end
  end
end

function G.resized(event)
  local L = storage.legend
  local menu = L and L.menus and L.menus[event.player_index]
  if not menu then return end
  local p = game.get_player(event.player_index)
  if not (p and p.character and p.character.valid and p.gui.screen[WINDOW]) then return end
  local home, room, inside = S.context(p)
  if home and menu.home == home.id and menu.force == p.force.index and menu.inside == inside then
    view(p, home, room, inside, not room and menu.offer or nil)
  else close(p) end
end

function G.removed(event)
  service.clear(event.player_index)
  local L = storage.legend
  if L and L.menus then L.menus[event.player_index] = nil end
  if L and L.anchor_left then L.anchor_left[event.player_index] = nil end
  if L and L.last_hall then L.last_hall[event.player_index] = nil end
end

function G.click(event)
  local el = event.element
  if not (el and el.valid) then return end
  local action = el.tags.pd_expedition
  if type(action) ~= "string" then return end
  local p = game.get_player(event.player_index)
  if not p then return end
  if action == "close" then close(p); return end
  if not (p.character and p.character.valid) then close(p); return end
  local home, room, inside = S.context(p)
  local bar = p.gui.top[BAR]
  local menu = storage.legend.menus and storage.legend.menus[p.index]
  if action == "rescue" then
    local lake = not home and island(p)
    if lake and bar and bar.tags.id == lake.id and el.parent == bar and not p.physical_vehicle
        and p.controller_type == defines.controllers.character then
      kinds.by_name.gates.action(lake, p, "shore", K)
      refresh(p)
    end
    return
  end
  if action == "open" or action == "exit" or action == "claim" or action:sub(1, 4) == "act:" then
    local from_window = inside and menu and menu.controls and menu.controls.valid and el.parent == menu.controls
      and menu.room == room.id and menu.force == p.force.index
    if not from_window and (not bar or bar.tags.id ~= (inside and room.id or home and home.id)) then return end
    if action == "open" then G.open(p)
    elseif action == "claim" then
      cargo.collect(home and home.cargo and home or room, p)
      refresh(p)
    elseif inside and action == "exit" then E.leave(p, room)
    elseif inside and not p.physical_vehicle and p.controller_type == defines.controllers.character
      and active_controls(room) then
      local kind = kinds.for_site(room)
      if practice.supported(room) then practice.action(room,p,action:sub(5))
      elseif kind.action and not room.committed then kind.action(room,p,action:sub(5),K) end
      refresh(p)
    end
    return
  end
  if not (menu and home and menu.home == home.id and menu.force == p.force.index and inside == menu.inside
      and menu.room == (room and room.id) and home.state == menu.state) then close(p); return end
  local i = tonumber(action:match("^pack%-([1-4])$"))
  local offer = menu.offer
  if offer and not room and not offer.finds then
    -- An unconfirmed menu can outlive an update. Show the new terms first.
    view(p, home, room, inside)
    return
  end
  if i and offer and not room then
    if cargo.required(offer) == 1 then
      for j, pick in ipairs(menu.picks) do
        offer.picked[j], pick.toggled = j == i, j == i
      end
    else
      offer.picked[i] = not offer.picked[i]
      el.toggled = offer.picked[i]
    end
    if menu.kit and menu.kit.valid then show_kit(menu.kit, offer) end
    if menu.ok and menu.ok.valid then menu.ok.enabled = cargo.valid(offer) end
  elseif action == "prepare" and not room and offer and not inside and cargo.valid(offer) then
    local new_room = S.prepare(home, offer)
    if new_room then view(p, home, new_room, false) else p.print(msg("unavailable")); close(p) end
  elseif action == "collect" then
    -- Older rooms may own the only receipt. Resolve it exactly as the
    -- displayed balance and the top-bar claim do, never from menu.offer.
    cargo.collect(home.cargo and home or room, p)
    view(p, home, room, inside)
  elseif action == "enter" and not inside and room then
    if E.enter(p, home, room) then close(p); refresh(p) end
  elseif action == "leave" and inside then
    if E.leave(p, room) then close(p); refresh(p) end
  end
end

-- A read-only view over the same receipts as the local panel, never a remote
-- claim. Do not copy balances into storage or add a per-tick journal scan.
local PAGE_SIZE = 4
local function progress(home, sites, force)
  if home.state == "solved" then return victory.won_at(home, force, sites) and "complete" or "visitor" end
  if home.state == "ruined" then return "failed" end
  local room = sites[home.room]
  if home.unavailable or home.room and (not room or room.state == "lost") then return "unavailable" end
  if not room then return "found" end
  if room.state == "waiting" or room.state == "building" then return "building" end
  return room.entered and "started" or "prepared"
end

-- A deleted entrance has no spatial index or GUI. Never chart it again or
-- issue a second receipt. The original spot (or the team's spawn if its
-- entire surface vanished) is the only physical recovery point.
local function recovery(home, sites, player)
  if not (home and home.portal and home.state == "lost") then return end
  local receipt = home.cargo and home or sites[home.room]
  -- Unlike a physical chest, the command can be addressed by guessing an ID.
  -- Never extend the abandoned-force fallback to remote receipt lookup.
  if not (cargo.owed(receipt) and receipt.cargo.teams[player.force.index]) then return end
  local surface = K.surface(home)
  if surface then return surface, home, receipt end
  surface = game.get_surface("nauvis")
  if surface then return surface, player.force.get_spawn_position(surface), receipt end
end

function G.journal(player, page)
  local sites = storage.legend and storage.legend.sites or {}
  local force, count, due = player.force.index, 0, 0
  local rows = {}
  for _, home in pairs(sites) do
    local found = home.found and home.found[force]
    if found and home.portal and not home.forced and not home.parent then
      local surface, at
      if home.state == "lost" then surface, at = recovery(home, sites, player)
      else surface = K.surface(home) end
      -- A recovered victory remains in the journal, but its former address
      -- is no longer a destination or an invitation to collect anything.
      local archived = home.state == "lost" and not at and victory.won_at(home, force, sites)
      if archived or surface and surface.valid then
        local receipt = home.cargo and home or sites[home.room]
        local claim = not archived and cargo.can_claim(receipt, player)
        count = count + 1
        if claim then due = due + 1 end
        if page then rows[count] = { home = home, receipt = receipt, surface = surface and surface.name,
          claim = claim, found = type(found) == "number" and found or -1, recovery = at } end
      end
    end
  end
  if not page then
    if count > 0 then player.print(msg("journal-hint", count, due)) end
    return
  end
  if page == 1 then
    local line = afterglow.transmission(sites, force)
    if line then player.print(line) end
  end
  if count == 0 then player.print(msg("journal-empty")); return end
  table.sort(rows, function(a, b)
    if a.claim ~= b.claim then return a.claim end
    if a.found ~= b.found then return a.found > b.found end
    return a.home.id < b.home.id
  end)
  local pages = math.ceil(count / PAGE_SIZE)
  page = math.max(1, math.min(page, pages))
  player.print(msg("journal-page", page, pages, due))
  for i = (page - 1) * PAGE_SIZE + 1, math.min(page * PAGE_SIZE, count) do
    local row = rows[i]
    local home = row.home
    local at = row.recovery or home
    local gps = row.surface and string.format(" [gps=%d,%d,%s]", math.floor(at.x), math.floor(at.y), row.surface) or ""
    local status
    if row.recovery then
      status = msg("journal-recovery", home.id)
      if victory.won_at(home, force, sites) then status = { "", msg("journal-complete"), " · ", status } end
    elseif not row.surface then status = msg("journal-archived")
    else status = msg("journal-" .. progress(home, sites, force)) end
    local line = { "", S.caption(home), gps, " · ", status }
    if row.claim then
      local total = 0
      local pending = row.receipt.cargo.pending
      for _, stack in ipairs(pending) do total = total + stack.count end
      line[#line + 1] = msg("journal-due", total, #pending)
    end
    local manifest = row.receipt and row.receipt.cargo
    local finds = manifest and manifest.finds
    if finds and manifest.paid and finds.earned and finds.base[1] and (row.claim or manifest.teams[force]) then
      local first = finds.base[1]
      line[#line + 1] = { "", "\n", receipt_summary(finds), " · ", stack_text(first), " · ", quality_name(first) }
    elseif home.state == "dormant" and not home.unavailable and (finds or not home.room) then
      line[#line + 1] = { "", "\n", prospect(kinds.for_site(home), finds) }
    end
    if home.result then line[#line + 1] = { "", "\n", home.result } end
    if home.state == "lost" and home.crew and home.crew ~= "" then
      line[#line + 1] = { "", "\n", msg("crew", home.crew) }
    end
    local margin = home.state == "dormant" and not home.unavailable and notes.lesson(player.force, home.kind)
      or album.reply(player.force,home)
    if margin then line[#line + 1] = { "", "\n", margin } end
    local room = sites[home.room]
    if room and room.record then
      line[#line + 1] = { "", "\n", msg("record", K.clock(room.record.ticks), room.record.name) }
    end
    if room and room.state == "solved" and home.state == "solved" then
      local score = practice.summary(room)
      if score then line[#line+1] = {"","\n",score} end
      line[#line+1] = {"","\n",practice.note(room,player,true)}
    end
    player.print(line)
  end
end

-- A fallback for players who hide the top HUD. Still checks the physical
-- position and character; never acts on the surface of a remote camera.
function G.command(command)
  local p = command.player_index and game.get_player(command.player_index)
  if not (p and p.character and p.character.valid) then return end
  local id = command.parameter and command.parameter:match("^%s*recover%s+(%d+)%s*$")
  if id then
    local sites = storage.legend and storage.legend.sites or {}
    local surface, at, receipt = recovery(sites[tonumber(id)], sites, p)
    if surface and surface.index == p.physical_surface_index and K.dist(at, p.physical_position) <= 14
        and p.controller_type == defines.controllers.character and not p.physical_vehicle then
      cargo.collect(receipt, p)
    else p.print(msg("recovery-denied")) end
    return
  end
  local room = E.room(p.physical_surface_index)
  if room and command.parameter == "exit" then E.leave(p, room)
  elseif command.parameter == "shore" then
    -- An old world lake has no hall window if the top bar is hidden.
    local lake = room or island(p)
    if not lake or lake.kind ~= "gates" or lake.state ~= "solved" then p.print(msg("nearby"))
    elseif p.physical_vehicle or p.controller_type ~= defines.controllers.character then p.print(msg("on-foot"))
    else kinds.by_name.gates.action(lake, p, "shore", K) end
  elseif not G.open(p) then p.print(msg("nearby")) end
end

return G
