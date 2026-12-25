-- The entrance never grabs focus. A nearby player may inspect the monument or
-- commit the two named loads. Navigation and expedition state have separate owners.
local S = require("legendary.site")
local E = require("legendary.expedition")
local K = require("legendary.kit")
local cargo = require("legendary.cargo")
local relics = require("legendary.relics")
local kinds = require("legendary.kinds")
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
  label(body, msg("choose", quality and quality.localised_name or offer.quality), width, "caption_label")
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
  end
end

local function stack_text(stack)
  local item = prototypes.item[stack.name]
  return { "", item and "[item=" .. stack.name .. "] " or "", item and item.localised_name or stack.name,
    " × ", stack.count }
end

-- The picker owns only this label. Changing a pair must not rebuild the window,
-- lose the scroll position or ask the force for another offer.
local function show_kit(el, offer)
  local kit = cargo.recall(offer)
  if not kit then el.caption = msg("recall-pick"); return end
  if offer.recall_parts and not cargo.valid(offer) then el.caption = msg("recall-unavailable"); return end
  local items = { "" }
  for i, stack in ipairs(kit.items) do
    if i > 1 then items[#items + 1] = ", " end
    items[#items + 1] = stack_text(stack)
  end
  local q = prototypes.quality[offer.quality]
  el.caption = msg(kit.reserve and "recall-reserve" or "recall-kit", q and q.localised_name or offer.quality, items)
end

local function kit_label(body, offer, width)
  label(body, msg("recall-rule"), width, "caption_label")
  local el = label(body, "", width)
  show_kit(el, offer)
  return el
end

local function station(p, room, flow, width)
  if not (flow and flow.valid) then return end
  local kind = kinds.for_site(room)
  if kind.hud and (room.state == "dormant" or room.echo_chamber and room.state == "solved") then
    kind.hud(room, p, flow, K)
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
  if home.state == "dormant" or room and room.replaying then
    label(body, kind.brief and kind.brief(room) or { "pd-expedition-goal." .. home.kind }, width, "caption_label")
    if kind.lever then label(body, msg("levers"), width) end
    local anchor = relics.anchor_summary(p, room and room.surface)
    if anchor then label(body, anchor, width) end
  elseif home.result then label(body, home.result, width, "caption_label") end
  if home.finder and home.finder ~= "" then label(body, msg("finder", home.finder), width) end
  local receipt = home.cargo and home or room
  if receipt and receipt.cargo and receipt.cargo.paid then
    local kit = receipt.cargo.recall
    if kit then label(body, msg(kit.earned and "recall-earned" or "recall-assault"), width, "caption_label") end
    if cargo.can_claim(receipt, p) then
      if kit then label(body, msg("on-hand"), width) end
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
  local action, ok, kit
  if home.unavailable or (room and room.state == "lost") then
    label(body, msg("unavailable"), width)
  elseif room then
    if home.state == "dormant" and room.cargo and room.cargo.recall then
      kit_label(body, room.cargo, width)
    end
    if waiting then
      label(body, msg("assembling"), width)
    else
      if home.state == "solved" then label(body, msg("solved"), width, "caption_label") end
      if home.state == "ruined" then label(body, msg("ruined"), width, "caption_label") end
      if home.crew and home.crew ~= "" then label(body, msg("crew", home.crew), width) end
      if room.record then label(body, msg("record", K.clock(room.record.ticks), room.record.name), width) end
      if room.cargo and room.cargo.picked then
        local picked = {}
        for i, enabled in ipairs(room.cargo.picked) do if enabled then picked[#picked + 1] = msg(cargo.categories[i]) end end
        label(body, msg("accepted", picked[1], picked[2]), width, "caption_label")
      end
      if not inside then action = "enter" end
    end
  elseif home.state == "dormant" then
    offer = offer or cargo.preview(home, kind, p.force)
    if prototypes.item[offer.relic] then
      label(body, msg("relic", prototypes.item[offer.relic].localised_name, offer.relic_count), width, "caption_label")
    end
    choices(body, offer, width)
    if offer.recall_parts then kit = kit_label(body, offer, width) end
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
    room = room and room.id, inside = inside, force = p.force.index, ok = ok, kit = kit,
    revision = receipt and receipt.cargo and receipt.cargo.revision,
    controls = controls, width = width, replaying = room and room.replaying }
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
  if menu then
    if not home or menu.home ~= home.id or menu.inside ~= inside or menu.force ~= p.force.index or not p.gui.screen[WINDOW] then close(p)
    elseif menu.state ~= home.state or menu.room ~= (room and room.id)
        or home.cargo and menu.revision ~= home.cargo.revision
        or room and menu.replaying ~= room.replaying
        or menu.waiting and room and room.state ~= "waiting" and room.state ~= "building" then
      view(p, home, room, inside)
    elseif inside and menu.controls then
      station(p, room, menu.controls, menu.width)
    end
  end
  if not inside and not home then remove_bar(p); return end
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
  local receipt = home and home.cargo and home or room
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
  local p = game.get_player(event.player_index)
  if p and storage.legend then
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
      and (room.state == "dormant" or room.echo_chamber and room.state == "solved") then
      local kind = kinds.for_site(room)
      if kind.action then kind.action(room, p, action:sub(5), K); refresh(p) end
    end
    return
  end
  if not (menu and home and menu.home == home.id and menu.force == p.force.index and inside == menu.inside
      and menu.room == (room and room.id) and home.state == menu.state) then close(p); return end
  local i = tonumber(action:match("^pack%-([1-4])$"))
  local offer = menu.offer
  if i and offer and not room then
    offer.picked[i] = not offer.picked[i]
    el.toggled = offer.picked[i]
    if menu.kit and menu.kit.valid then show_kit(menu.kit, offer) end
    if menu.ok and menu.ok.valid then menu.ok.enabled = cargo.valid(offer) end
  elseif action == "prepare" and not room and offer and not inside and cargo.valid(offer) then
    local new_room = S.prepare(home, offer)
    if new_room then view(p, home, new_room, false) else p.print(msg("unavailable")); close(p) end
  elseif action == "collect" and home.cargo then
    cargo.collect(home, p)
    view(p, home, room, inside)
  elseif action == "enter" and not inside and room then
    if E.enter(p, home, room) then close(p); refresh(p) end
  elseif action == "leave" and inside then
    if E.leave(p, room) then close(p); refresh(p) end
  end
end

-- A fallback for players who hide the top HUD. Still checks the physical
-- position and character; never acts on the surface of a remote camera.
function G.command(command)
  local p = command.player_index and game.get_player(command.player_index)
  if not (p and p.character and p.character.valid) then return end
  local room = E.room(p.physical_surface_index)
  if room and command.parameter == "exit" then E.leave(p, room)
  elseif not G.open(p) then p.print(msg("nearby")) end
end

return G
