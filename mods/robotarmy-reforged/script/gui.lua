-- GUI: the army window (shortcut / hotkey) and the panel next to a droid assembler or
-- guard station.
--
-- Army window: squad thresholds of the force (hunt size, retreat size, hunt radius), recall /
-- release all squads, and the list of squads with their composition, health, kills, state and
-- actions (show on map, pick, patrol the base, load into a drop pod, recall / release).
-- Spawner panel: droids waiting to be deployed; assemblers show the squad gathering at them and
-- set their rally point, guard stations set their garrison size.
-- Counter panel: what every signal of the droid counter means and its current value.
-- Element names are prefixed "robotarmy_"; actions are in the element tags.
local shared = require("lib.shared")
local config = require("script.config")
local state = require("script.state")
local Squad = require("script.squad")
local tools = require("script.tools")
local droids = require("script.droids")
local util = require("script.util")
local spawners = require("script.spawners")
local territory = require("script.territory")
local pods = require("script.pods")
local circuit = require("script.circuit")
local queue = require("script.deployments")
local PAGE_SIZE = 12

local gui = {}

local WINDOW = "robotarmy_army"
local PANEL = "robotarmy_spawner"
local COUNTER_PANEL = "robotarmy_counter"
local MAX_KINDS = 4 -- droid kinds shown per squad row

------------------------------------------------------------------------------------------
-- Thresholds

local function clamp(value, spec)
  value = math.floor(value / spec.step + 0.5) * spec.step
  if value < spec.min then return spec.min end
  if value > spec.max then return spec.max end
  return value
end

--- Sets a squad threshold of a force; keeps retreat size below hunt size.
function gui.set_threshold(fd, key, value)
  local spec = shared.thresholds[key]
  if not spec or type(value) ~= "number" or value ~= value then return end
  local t = fd.thresholds
  t[key] = clamp(value, spec)
  if t.retreat_size >= t.hunt_size then t.retreat_size = math.max(1, t.hunt_size - 1) end
  fd.threshold_revision = (fd.threshold_revision or 0) + 1
  for _, squad in pairs(fd.squads) do
    if not Squad.is_guard(squad) then squad.order.dirty = true end
  end
end

------------------------------------------------------------------------------------------
-- Army window

local function window_of(player)
  return player.gui.screen[WINDOW]
end

local function sync_thresholds(window, fd)
  local box = window.robotarmy_body.robotarmy_thresholds
  for _, key in pairs(shared.threshold_order) do
    local value = fd.thresholds[key]
    local slider = box["robotarmy_slider_" .. key]
    local field = box["robotarmy_field_" .. key]
    if slider.slider_value ~= value then slider.slider_value = value end
    if tonumber(field.text) ~= value then field.text = tostring(value) end
  end
end

--- Droid kinds of a squad (most numerous first, all ranks of a kind together), the health share,
--- the kills and the number of veterans of the squad.
local function composition(squad)
  local counts, order = {}, {}
  local health, max_health, kills, veterans = 0, 0, 0, 0
  local kill_table = storage.kills
  for unit_number, member in pairs(squad.members) do
    if Squad.owns(squad, member) then
      health = health + member.health
      max_health = max_health + member.max_health
      kills = kills + (kill_table[unit_number] or 0)
      local unit = member.name
      if (droids.rank[unit] or 0) > 0 then veterans = veterans + 1 end
      local name = droids.kind[unit] or unit
      if not counts[name] then order[#order + 1] = name end
      counts[name] = (counts[name] or 0) + 1
    end
  end
  table.sort(order, function(a, b)
    if counts[a] ~= counts[b] then return counts[a] > counts[b] end
    return a < b
  end)
  return counts, order, max_health > 0 and health / max_health or 1, kills, veterans
end

-- Reuse the displayed kinds while their order and the overflow marker still match.
local function sync_kinds(kinds, counts, order)
  local children = kinds.children
  local shown = math.min(#order, MAX_KINDS)
  local overflow = #order > MAX_KINDS
  local same = #children == shown + (overflow and 1 or 0)
  if same and overflow then same = children[shown + 1].type == "label" end
  if same then
    for i = 1, shown do
      local child = children[i]
      if child.type ~= "sprite-button" or child.sprite ~= "item/" .. order[i] then
        same = false
        break
      end
    end
  end
  if same then
    for i = 1, shown do
      local count = counts[order[i]]
      if children[i].number ~= count then children[i].number = count end
    end
    return
  end
  kinds.clear()
  for i = 1, shown do
    local name = order[i]
    kinds.add({
      type = "sprite-button",
      sprite = "item/" .. name,
      number = counts[name],
      style = "transparent_slot",
      tooltip = {"entity-name." .. name},
      ignored_by_interaction = true,
    })
  end
  if overflow then kinds.add({type = "label", caption = "…"}) end
end

local function fill_row(row, squad)
  row.robotarmy_status.caption = {"robotarmy-gui.status-" .. Squad.status(squad)}
  local garrison = Squad.is_guard(squad)
  local hold = row.robotarmy_hold
  hold.visible = not garrison
  hold.sprite = squad.hold and "utility/play" or "utility/backward_arrow_black"
  hold.tooltip = squad.hold and {"robotarmy-gui.release"} or {"robotarmy-gui.recall"}
  local patrolling = squad.mode == Squad.MODE.patrol or (squad.qrf and squad.qrf.mode == Squad.MODE.patrol)
  local patrol = row.robotarmy_patrol
  patrol.visible = not garrison
  patrol.toggled = patrolling and true or false
  patrol.tooltip = patrolling and {"robotarmy-gui.patrol-stop"} or {"robotarmy-gui.patrol"}
  row.robotarmy_load.visible = not garrison
  local counts, order, health, kills, veterans = composition(squad)
  local bar = row.robotarmy_health
  bar.value = health
  bar.tooltip = {"robotarmy-gui.squad-health", math.floor(health * 100 + 0.5)}
  row.robotarmy_kills.caption = {"robotarmy-gui.squad-kills", kills}
  row.robotarmy_kills.tooltip = {"robotarmy-gui.squad-kills-tooltip", kills, veterans}
  sync_kinds(row.robotarmy_kinds, counts, order)
end

local function add_row(list, squad)
  local row = list.add({type = "flow", name = tostring(squad.id), direction = "horizontal"})
  row.style.vertical_align = "center"
  row.style.horizontal_spacing = 8
  local id = row.add({type = "label", caption = {"robotarmy-gui.squad-number", squad.id}, style = "bold_label"})
  id.style.minimal_width = 48
  local kinds = row.add({type = "flow", name = "robotarmy_kinds", direction = "horizontal"})
  kinds.style.minimal_width = 4 * 40
  kinds.style.horizontal_spacing = 0
  local bar = row.add({type = "progressbar", name = "robotarmy_health", value = 1})
  bar.style.width = 60
  bar.style.color = {0.3, 0.85, 0.3}
  local kills = row.add({type = "label", name = "robotarmy_kills"})
  kills.style.minimal_width = 56
  local status = row.add({type = "label", name = "robotarmy_status"})
  status.style.minimal_width = 110
  row.add({type = "empty-widget"}).style.horizontally_stretchable = true
  local function button(action, sprite, tooltip)
    row.add({
      type = "sprite-button",
      name = "robotarmy_" .. action,
      sprite = sprite,
      style = "tool_button",
      tooltip = tooltip,
      tags = {robotarmy = action, squad = squad.id},
    })
  end
  button("locate", "utility/gps_map_icon", {"robotarmy-gui.locate"})
  button("select", "utility/select_icon_black", {"robotarmy-gui.select"})
  button("patrol", "virtual-signal/signal-recycle", {"robotarmy-gui.patrol"})
  button("load", "item/" .. shared.pod.item, {"robotarmy-gui.load", shared.pod.capacity, shared.pod.load_range})
  button("hold", "utility/backward_arrow_black", {"robotarmy-gui.recall"})
  fill_row(row, squad)
end

-- Reused only within one refresh, never across ticks or ownership changes.
local function roster(fd)
  local view = {ids = {}, total = 0}
  for id, squad in pairs(fd.squads) do
    if squad.size > 0 then
      view.ids[#view.ids + 1] = id
      view.total = view.total + squad.size
    end
  end
  table.sort(view.ids)
  return view
end

local function pager_of(body)
  if body.robotarmy_pages then return body.robotarmy_pages end
  local pager = body.add({type = "flow", name = "robotarmy_pages", direction = "horizontal"})
  pager.style.vertical_align = "center"
  pager.add({type = "button", name = "previous", caption = {"robotarmy-gui.previous"}, tags = {robotarmy = "previous"}})
  pager.add({type = "label", name = "page_number", style = "bold_label"})
  pager.add({type = "button", name = "following", caption = {"robotarmy-gui.next"}, tags = {robotarmy = "next"}})
  return pager
end

local function refresh_window(player, window, view)
  if not window.valid then return end
  local fd = state.force_data(player.force)
  view = view or roster(fd)
  local body, frame = window.robotarmy_body, window.robotarmy_list_frame
  local list, ids = frame.robotarmy_scroll.robotarmy_list, view.ids
  local pages = math.max(1, math.ceil(#ids / PAGE_SIZE))
  local saved = storage.windows[player.index]
  local page = math.max(1, math.min(pages, type(saved) == "number" and saved or 1))
  storage.windows[player.index] = page
  local pager = pager_of(body)
  pager.visible = pages > 1
  pager.previous.enabled = page > 1
  pager.following.enabled = page < pages
  pager.page_number.caption = {"robotarmy-gui.page", page, pages}
  body.robotarmy_summary_flow.robotarmy_summary.caption = {"robotarmy-gui.summary", #ids, view.total}
  if body.tags.revision ~= (fd.threshold_revision or 0) then
    sync_thresholds(window, fd)
    body.tags = {revision = fd.threshold_revision or 0}
  end
  local first = (page - 1) * PAGE_SIZE + 1
  local last = math.min(#ids, first + PAGE_SIZE - 1)
  local rows = list.children
  local replace = #rows ~= last - first + 1
  if not replace then
    for i, row in ipairs(rows) do
      if tonumber(row.name) ~= ids[first + i - 1] then replace = true; break end
    end
  end
  if replace then list.clear() end
  for i = first, last do
    local squad = fd.squads[ids[i]]
    if replace then add_row(list, squad) else fill_row(rows[i - first + 1], squad) end
  end
  frame.robotarmy_empty.visible = #ids == 0
end

function gui.close_window(player)
  local window = window_of(player)
  if window then window.destroy() end
  storage.windows[player.index] = nil
  player.set_shortcut_toggled(shared.army_shortcut, false)
end

function gui.open_window(player)
  gui.close_window(player)
  local fd = state.force_data(player.force)
  local window = player.gui.screen.add({type = "frame", name = WINDOW, direction = "vertical"})
  window.auto_center = true

  local title = window.add({type = "flow", direction = "horizontal"})
  title.drag_target = window
  title.style.horizontal_spacing = 8
  title.add({type = "label", caption = {"robotarmy-gui.title"}, style = "frame_title", ignored_by_interaction = true})
  local drag = title.add({type = "empty-widget", style = "draggable_space_header", ignored_by_interaction = true})
  drag.style.horizontally_stretchable = true
  drag.style.height = 24
  title.add({
    type = "sprite-button",
    sprite = "utility/close",
    style = "frame_action_button",
    tooltip = {"gui.close"},
    tags = {robotarmy = "close"},
  })

  local body = window.add({type = "frame", name = "robotarmy_body", direction = "vertical", style = "inside_shallow_frame_with_padding"})
  body.style.horizontally_stretchable = true
  local summary = body.add({type = "flow", name = "robotarmy_summary_flow", direction = "horizontal"})
  summary.style.vertical_align = "center"
  summary.add({type = "label", name = "robotarmy_summary", style = "bold_label"})
  summary.add({type = "empty-widget"}).style.horizontally_stretchable = true
  summary.add({type = "button", caption = {"robotarmy-gui.recall-all"}, tooltip = {"robotarmy-gui.recall-all-tooltip"}, tags = {robotarmy = "recall_all"}})
  summary.add({type = "button", caption = {"robotarmy-gui.release-all"}, tooltip = {"robotarmy-gui.release-all-tooltip"}, tags = {robotarmy = "release_all"}})
  body.add({type = "line"})
  body.add({type = "label", caption = {"robotarmy-gui.thresholds"}, style = "caption_label"})
  local box = body.add({type = "table", name = "robotarmy_thresholds", column_count = 3})
  box.style.horizontal_spacing = 12
  box.style.vertical_align = "center"
  for _, key in pairs(shared.threshold_order) do
    local spec = shared.thresholds[key]
    box.add({type = "label", caption = {"robotarmy-gui." .. key}, tooltip = {"robotarmy-gui." .. key .. "-tooltip"}})
    local slider = box.add({
      type = "slider",
      name = "robotarmy_slider_" .. key,
      minimum_value = spec.min,
      maximum_value = spec.max,
      value = fd.thresholds[key],
      value_step = spec.step,
      tags = {robotarmy = "threshold", key = key},
    })
    slider.style.width = 200
    local field = box.add({
      type = "textfield",
      name = "robotarmy_field_" .. key,
      text = tostring(fd.thresholds[key]),
      numeric = true,
      allow_decimal = false,
      allow_negative = false,
      lose_focus_on_confirm = true,
      style = "short_number_textfield",
      tags = {robotarmy = "threshold", key = key},
    })
    field.style.width = 64
  end
  body.add({type = "line"})
  local hint = body.add({type = "label", caption = {"robotarmy-gui.hint"}})
  hint.style.single_line = false
  hint.style.maximal_width = 620
  hint.style.font_color = {0.8, 0.8, 0.8}

  local list_frame = window.add({type = "frame", name = "robotarmy_list_frame", direction = "vertical", style = "inside_deep_frame"})
  local scroll = list_frame.add({type = "scroll-pane", name = "robotarmy_scroll", horizontal_scroll_policy = "never"})
  scroll.style.maximal_height = 400
  scroll.style.minimal_width = 640
  scroll.style.padding = 8
  local list = scroll.add({type = "flow", name = "robotarmy_list", direction = "vertical"})
  list.style.vertical_spacing = 4
  local empty = list_frame.add({type = "label", name = "robotarmy_empty", caption = {"robotarmy-gui.no-squads"}})
  empty.style.single_line = false
  empty.style.maximal_width = 520
  empty.style.padding = 8

  storage.windows[player.index] = 1
  player.set_shortcut_toggled(shared.army_shortcut, true)
  player.opened = window -- E / Esc close it
  refresh_window(player, window)
end

function gui.toggle_window(player)
  if window_of(player) then gui.close_window(player) else gui.open_window(player) end
end

------------------------------------------------------------------------------------------
-- Spawner panel (next to the machine window)

local function spawner_status(record)
  local waiting = queue.size(record)
  if waiting > 0 then
    return {"robotarmy-gui.spawner-waiting", waiting}
  end
  return {"robotarmy-gui.spawner-ready"}
end

local function garrison_now(record)
  local fd = storage.forces[record.entity.force.index]
  local id = fd and fd.station_squad[record.entity.unit_number]
  local squad = id and storage.squads[id]
  return squad and squad.size or 0
end

--- Squad gathering at an assembler: the nearest squad of the force around its spawn point.
local function gathering(record)
  local entity = record.entity
  local fd = storage.forces[entity.force.index]
  if not fd then return nil end
  local squad = Squad.find_near(fd, entity.surface_index, Squad.retreat_position(entity), config.AT_ASSEMBLER_RANGE, nil, true)
  if squad then return squad, fd end
  return nil, fd
end

local function refresh_panel(player, panel)
  local record = storage.spawners[panel.tags.unit_number]
  if not (record and record.entity.valid and record.entity.force == player.force) then
    panel.destroy()
    return
  end
  local inner = panel.robotarmy_inner
  inner.robotarmy_status.caption = spawner_status(record)
  if record.station then
    local controls = inner.robotarmy_garrison_flow
    if controls.robotarmy_garrison_slider.slider_value ~= record.garrison then
      controls.robotarmy_garrison_slider.slider_value = record.garrison
      controls.robotarmy_garrison_field.text = tostring(record.garrison)
    end
    inner.robotarmy_garrison_now.caption = {"robotarmy-gui.garrison-now", garrison_now(record), record.garrison}
  else
    local squad, fd = gathering(record)
    local hunt = fd and fd.thresholds.hunt_size or shared.thresholds.hunt_size.default
    if squad then
      inner.robotarmy_gathering.caption = {"robotarmy-gui.gathering", squad.id, squad.size, hunt}
    else
      inner.robotarmy_gathering.caption = {"robotarmy-gui.gathering-none", hunt}
    end
    local rally = record.rally
    inner.robotarmy_rally.caption = rally
      and {"robotarmy-gui.rally-at", math.floor(util.distance(rally, record.entity.position) + 0.5)}
      or {"robotarmy-gui.rally-none"}
    inner.robotarmy_rally_flow.robotarmy_rally_clear.enabled = rally ~= nil
  end
end

function gui.open_panel(player, entity)
  local anchor_gui = player.gui.relative
  if anchor_gui[PANEL] then anchor_gui[PANEL].destroy() end
  local record = storage.spawners[entity.unit_number]
  if not record then return end
  local panel = anchor_gui.add({
    type = "frame",
    name = PANEL,
    direction = "vertical",
    caption = {"robotarmy-gui.panel-title"},
    anchor = {
      gui = defines.relative_gui_type.assembling_machine_gui,
      position = defines.relative_gui_position.right,
      names = {shared.buildings.assembler, shared.buildings.station},
    },
    tags = {unit_number = entity.unit_number},
  })
  local inner = panel.add({type = "frame", name = "robotarmy_inner", direction = "vertical", style = "inside_shallow_frame_with_padding"})
  inner.style.width = 280
  if record.station then
    inner.add({type = "label", caption = {"robotarmy-gui.garrison"}, tooltip = {"robotarmy-gui.garrison-tooltip"}, style = "caption_label"})
    local flow = inner.add({type = "flow", name = "robotarmy_garrison_flow", direction = "horizontal"})
    flow.style.vertical_align = "center"
    local slider = flow.add({
      type = "slider",
      name = "robotarmy_garrison_slider",
      minimum_value = shared.garrison.min,
      maximum_value = shared.garrison.max,
      value = record.garrison,
      value_step = 1,
      tags = {robotarmy = "garrison", unit_number = entity.unit_number},
    })
    slider.style.width = 170
    flow.add({
      type = "textfield",
      name = "robotarmy_garrison_field",
      text = tostring(record.garrison),
      numeric = true,
      allow_decimal = false,
      allow_negative = false,
      lose_focus_on_confirm = true,
      style = "very_short_number_textfield",
      tags = {robotarmy = "garrison", unit_number = entity.unit_number},
    })
    inner.add({type = "label", name = "robotarmy_garrison_now"})
  else
    local hint = inner.add({type = "label", caption = {"robotarmy-gui.assembler-hint"}})
    hint.style.single_line = false
    hint.style.maximal_width = 256
    inner.add({type = "label", name = "robotarmy_gathering"})
    inner.add({type = "line"})
    inner.add({type = "label", name = "robotarmy_rally", tooltip = {"robotarmy-gui.rally-tooltip", shared.rally_range}})
    local flow = inner.add({type = "flow", name = "robotarmy_rally_flow", direction = "horizontal"})
    flow.add({type = "button", name = "robotarmy_rally_set", caption = {"robotarmy-gui.rally-set-button"},
      tooltip = {"robotarmy-gui.rally-tooltip", shared.rally_range}, tags = {robotarmy = "rally_set", unit_number = entity.unit_number}})
    flow.add({type = "button", name = "robotarmy_rally_clear", caption = {"robotarmy-gui.rally-clear-button"},
      tags = {robotarmy = "rally_clear", unit_number = entity.unit_number}})
  end
  local status = inner.add({type = "label", name = "robotarmy_status"})
  status.style.single_line = false
  status.style.maximal_width = 256
  refresh_panel(player, panel)
end

function gui.close_panel(player)
  local panel = player.gui.relative[PANEL]
  if panel then panel.destroy() end
end

------------------------------------------------------------------------------------------
-- Counter panel (next to the droid counter window)

local function refresh_counter_panel(player, panel)
  local fd = storage.forces[player.force.index]
  local number = panel.tags.unit_number
  local entity = fd and number and fd.counters[number]
  if not (entity and entity.valid and entity.force == player.force) then panel.destroy(); return end
  local values = {}
  if fd then values = next(fd.counter_values) and fd.counter_values or circuit.values(fd) end
  local list = panel.robotarmy_inner.robotarmy_signals
  for _, s in pairs(shared.signals) do
    list["robotarmy_value_" .. s.name].caption = tostring(values[s.name] or 0)
  end
  local kinds = panel.robotarmy_inner.robotarmy_kinds
  for _, kind in ipairs(droids.kinds) do
    local n = values[kind.unit] or 0
    local slot = kinds[kind.unit]
    if not slot and n > 0 then
      slot = kinds.add({type = "sprite-button", name = kind.unit, sprite = "item/" .. kind.unit,
        number = n, style = "transparent_slot", tooltip = {"robotarmy-gui.counter-kind", {"entity-name." .. kind.unit}}})
    end
    if slot then
      slot.visible = n > 0
      if n > 0 and slot.number ~= n then slot.number = n end
    end
  end
end

function gui.close_counter_panel(player)
  local panel = player.gui.relative[COUNTER_PANEL]
  if panel then panel.destroy() end
end

function gui.open_counter_panel(player, entity)
  local anchor_gui = player.gui.relative
  if anchor_gui[COUNTER_PANEL] then anchor_gui[COUNTER_PANEL].destroy() end
  local panel = anchor_gui.add({
    type = "frame",
    name = COUNTER_PANEL,
    tags = {unit_number = entity.unit_number},
    direction = "vertical",
    caption = {"robotarmy-gui.counter-title"},
    anchor = {
      gui = defines.relative_gui_type.constant_combinator_gui,
      position = defines.relative_gui_position.right,
      names = {shared.buildings.counter},
    },
  })
  local inner = panel.add({type = "frame", name = "robotarmy_inner", direction = "vertical", style = "inside_shallow_frame_with_padding"})
  inner.style.width = 340
  local hint = inner.add({type = "label", caption = {"robotarmy-gui.counter-hint"}})
  hint.style.single_line = false
  hint.style.maximal_width = 316
  local list = inner.add({type = "table", name = "robotarmy_signals", column_count = 3})
  list.style.horizontal_spacing = 8
  list.style.vertical_align = "center"
  for _, s in pairs(shared.signals) do
    list.add({type = "sprite", sprite = "virtual-signal/" .. s.name, tooltip = {"virtual-signal-description." .. s.name}})
    local name = list.add({type = "label", caption = {"virtual-signal-name." .. s.name}, tooltip = {"virtual-signal-description." .. s.name}})
    name.style.minimal_width = 230
    list.add({type = "label", name = "robotarmy_value_" .. s.name, style = "bold_label"})
  end
  inner.add({type = "line"})
  inner.add({type = "label", caption = {"robotarmy-gui.counter-kinds"}, style = "caption_label"})
  local kinds = inner.add({type = "table", name = "robotarmy_kinds", column_count = 7})
  kinds.style.horizontal_spacing = 0
  refresh_counter_panel(player, panel)
end

local function set_garrison(player, unit_number, value)
  local record = storage.spawners[unit_number]
  if not (record and record.station and record.entity.valid) then return end
  if record.entity.force.index ~= player.force.index then return end
  record.garrison = clamp(value, {min = shared.garrison.min, max = shared.garrison.max, step = 1})
  local panel = player.gui.relative[PANEL]
  if panel and panel.tags.unit_number == unit_number then
    local flow = panel.robotarmy_inner.robotarmy_garrison_flow
    if flow.robotarmy_garrison_slider.slider_value ~= record.garrison then
      flow.robotarmy_garrison_slider.slider_value = record.garrison
    end
    if tonumber(flow.robotarmy_garrison_field.text) ~= record.garrison then
      flow.robotarmy_garrison_field.text = tostring(record.garrison)
    end
    refresh_panel(player, panel)
  end
end

------------------------------------------------------------------------------------------
-- Events

function gui.refresh()
  local views
  for player_index in pairs(storage.windows) do
    local player = game.get_player(player_index)
    local window = player and window_of(player)
    if window then
      views = views or {}
      local force = player.force
      views[force.index] = views[force.index] or roster(state.force_data(force))
      refresh_window(player, window, views[force.index])
    else
      storage.windows[player_index] = nil
    end
  end
  for _, player in pairs(game.connected_players) do
    local panel = player.gui.relative[PANEL]
    if panel then refresh_panel(player, panel) end
    local counter = player.gui.relative[COUNTER_PANEL]
    if counter then refresh_counter_panel(player, counter) end
  end
end

--- Threshold changed in one window: show it in the other open windows of the force.
local function thresholds_changed(force)
  local fd = storage.forces[force.index]
  for player_index in pairs(storage.windows) do
    local player = game.get_player(player_index)
    local window = player and player.force == force and window_of(player)
    if window then sync_thresholds(window, fd) end
  end
end

local function on_value(event, value)
  local element = event.element
  local tags = element.tags
  local player = game.get_player(event.player_index)
  if not player or not value then return end
  if tags.robotarmy == "threshold" then
    gui.set_threshold(state.force_data(player.force), tags.key, value)
    thresholds_changed(player.force)
  elseif tags.robotarmy == "garrison" then
    set_garrison(player, tags.unit_number, value)
  end
end

function gui.on_value_changed(event)
  if not (event.element.valid and event.element.tags.robotarmy) then return end
  on_value(event, event.element.slider_value)
end

function gui.on_confirmed(event)
  local element = event.element
  if not (element.valid and element.tags.robotarmy and element.type == "textfield") then return end
  on_value(event, tonumber(element.text))
end

--- Recall (stay at the nearest assembler) or release (hunt again) a squad; garrisons are not touched.
--- A squad holding its landing site counts as released for "recall".
local function set_hold(squad, hold)
  if Squad.is_guard(squad) or squad.size <= 0 then return end
  if not hold then
    if squad.hold then
      squad.hold = nil -- back to automatic hunting
      squad.hold_pos = nil
      squad.order.dirty = true
    end
  elseif (not squad.hold or squad.hold_pos) and Squad.ensure_group(squad) then
    squad.hold = true
    squad.hold_pos = nil
    squad.qrf = nil
    if squad.mode == Squad.MODE.hunt or squad.mode == Squad.MODE.patrol then squad.mode = Squad.MODE.assemble end
    Squad.order_retreat(squad)
  end
end

--- Starts (on) or ends a patrol of the base; a garrison cannot patrol.
function gui.set_patrol(squad, on)
  if Squad.is_guard(squad) or squad.size <= 0 or not Squad.ensure_group(squad) then return end
  if on then
    squad.hold, squad.hold_pos = nil, nil
    Squad.leave_retreat(squad)
    if squad.qrf then
      squad.qrf.mode = Squad.MODE.patrol -- resumes patrolling after the response
    else
      squad.mode = Squad.MODE.patrol
    end
    territory.start(squad)
  else
    if squad.qrf and squad.qrf.mode == Squad.MODE.patrol then squad.qrf.mode = Squad.MODE.assemble end
    if squad.mode == Squad.MODE.patrol then squad.mode = Squad.MODE.assemble end
  end
  squad.order.dirty = true
  squad.order.tick = 0
end

function gui.on_click(event)
  local element = event.element
  if not element.valid then return end
  local action = element.tags.robotarmy
  if not action or element.get_mod() ~= script.mod_name then return end
  local player = game.get_player(event.player_index)
  if not player then return end
  if action == "previous" or action == "next" then
    local window = window_of(player)
    if window then
      local old = storage.windows[player.index]
      storage.windows[player.index] = (type(old) == "number" and old or 1) + (action == "next" and 1 or -1)
      refresh_window(player, window)
      window.robotarmy_list_frame.robotarmy_scroll.scroll_to_top()
    end
    return
  end
  if action == "close" then
    gui.close_window(player)
    return
  end
  if action == "recall_all" or action == "release_all" then
    local fd = storage.forces[player.force.index]
    if fd then
      local list = {}
      for _, squad in pairs(fd.squads) do list[#list + 1] = squad end
      for _, squad in pairs(list) do
        if not squad.deleted then set_hold(squad, action == "recall_all") end
      end
    end
    local window = window_of(player)
    if window then refresh_window(player, window) end
    return
  end
  if action == "rally_set" or action == "rally_clear" then
    local record = storage.spawners[element.tags.unit_number]
    if not (record and record.entity.valid and record.entity.force.index == player.force.index) then return end
    if action == "rally_set" then
      tools.start_rally_pick(player, element.tags.unit_number)
    else
      spawners.set_rally(record, nil)
      local panel = player.gui.relative[PANEL]
      if panel then refresh_panel(player, panel) end
    end
    return
  end
  local squad = storage.squads[element.tags.squad]
  if not squad or squad.force_index ~= player.force.index or squad.size <= 0 then return end
  if action == "locate" then
    if squad.surface.valid then
      player.set_controller({type = defines.controllers.remote, position = squad.pos, surface = squad.surface})
    end
  elseif action == "select" then
    tools.select(player, squad)
  elseif action == "hold" then
    set_hold(squad, not squad.hold) -- a squad holding its landing site is released
  elseif action == "patrol" then
    local patrolling = squad.mode == Squad.MODE.patrol or (squad.qrf and squad.qrf.mode == Squad.MODE.patrol)
    gui.set_patrol(squad, not patrolling)
  elseif action == "load" then
    pods.player_load(player, squad)
  end
  local window = window_of(player)
  if window then refresh_window(player, window) end
end

function gui.on_opened(event)
  local entity = event.entity
  if not (entity and entity.valid) then return end
  local player = game.get_player(event.player_index)
  if not player then return end
  if entity.force ~= player.force then return end
  if entity.name == shared.buildings.counter then
    gui.open_counter_panel(player, entity)
  elseif entity.name == shared.buildings.assembler or entity.name == shared.buildings.station then
    gui.open_panel(player, entity)
  end
end

function gui.on_closed(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  if event.element and event.element.valid and event.element.name == WINDOW then
    gui.close_window(player)
  end
  local entity = event.entity
  if entity and entity.valid and (entity.name == shared.buildings.assembler or entity.name == shared.buildings.station) then
    gui.close_panel(player)
  end
  if entity and entity.valid and entity.name == shared.buildings.counter then
    gui.close_counter_panel(player)
  end
end

--- Copy-paste between guard stations copies the garrison size; between droid assemblers, the rally
--- point (at the same offset from the machine).
function gui.on_settings_pasted(event)
  local source, destination = event.source, event.destination
  if not (source.valid and destination.valid) or source.name ~= destination.name or source.force ~= destination.force then return end
  local from, to = storage.spawners[source.unit_number], storage.spawners[destination.unit_number]
  if not (from and to) then return end
  if source.name == shared.buildings.station then
    to.garrison = from.garrison
  elseif source.name == shared.buildings.assembler then
    local rally = from.rally
    local p, q = source.position, destination.position
    spawners.set_rally(to, rally and {x = rally.x - p.x + q.x, y = rally.y - p.y + q.y} or nil)
  end
end

return gui
