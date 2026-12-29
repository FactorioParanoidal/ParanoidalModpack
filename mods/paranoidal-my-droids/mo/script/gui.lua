local C = require("mo.shared")
local Droid = require("mo.script.droid")
local U = require("field.runtime.common")
local M = {}

local function l(key, ...) return {"my-droids." .. key, ...} end

local function text(parent, name, caption, width)
  local element = parent.add{type = "label", name = name, caption = caption}
  element.style.single_line = false
  element.style.maximal_width = width
  return element
end

function M.paint(player, view)
  local pane = view.panel
  local dock = view.docks[pane.stations.selected_index]
  local valid = U.valid(dock) and dock.force == player.force and dock.surface == player.physical_surface
  local status, charge, body, duty, queued, occupied, reach
  if valid then status, charge, body, duty, queued, occupied, reach = Droid.inspect(dock) end
  local visible = duty ~= nil
  if pane.directive.visible ~= visible then pane.directive.visible = visible end
  if pane.load.visible ~= visible then pane.load.visible = visible end
  if pane.access.visible ~= visible then pane.access.visible = visible end
  if visible then
    local near = not not U.near(player, dock)
    if pane.directive.enabled ~= near then pane.directive.enabled = near end
    local access = near and "mo-next" or "mo-near"
    if view.access ~= access then view.access = access; pane.access.caption = l(access) end
    for i, name in ipairs(Droid.duties) do
      if name == duty and pane.directive.selected_index ~= i then pane.directive.selected_index = i end
    end
    if queued ~= view.queued or occupied ~= view.occupied or reach ~= view.reach then
      pane.load.caption = l("mo-load", occupied, C.backpack_slots, queued, reach)
      view.queued, view.occupied, view.reach = queued, occupied, reach
    end
  end
  if pane.status_line.visible ~= visible then pane.status_line.visible = visible end
  local key = status and status[1] or (body and "mo-online" or "mo-no-body")
  if view.status_key ~= key then
    pane.status_line.caption = status or l(key)
    view.status_key = key
  end
  local has_charge = charge ~= nil
  if pane.battery.visible ~= has_charge then pane.battery.visible = has_charge end
  if has_charge then
    local percent = math.floor(math.max(0, math.min(1, charge)) * 100 + 0.5)
    if view.battery_percent ~= percent then
      pane.battery.caption = l("mo-charge", percent)
      view.battery_percent = percent
    end
  end
end

function M.selection(player, view, element)
  local panel = view.panel
  if element == panel.directive then
    local dock = view.docks[panel.stations.selected_index]
    if U.near(player,dock) and dock.name==C.dock then Droid.set_duty(dock, element.selected_index) end
  elseif element ~= panel.stations then return end
  M.paint(player,view)
end

function M.refresh(player, view)
  local pane = view.panel
  local previous = view.docks[pane.stations.selected_index]
  local docks, captions = {}, {}
  if player.force.get_entity_count(C.dock) > 0 then
    local near = player.physical_surface.find_entities_filtered{name = C.dock, force = player.force,
      position = player.physical_position, radius = 40, limit = 33}
    table.sort(near, function(a, b) return a.unit_number < b.unit_number end)
    local selected = player.selected
    local focus = view.focus
    -- A bot under the cursor may be farther than 40 tiles from home. Only an
    -- explicit pair escapes the local list; changing duty still requires reach.
    if U.valid(focus) and focus.name==C.dock and focus.force == player.force and
        focus.surface == player.physical_surface then docks[1] = focus
    elseif U.near(player, selected) and selected.name == C.dock then docks[1] = selected end
    for i = 1, math.min(32, #near) do
      if near[i] ~= docks[1] then docks[#docks + 1] = near[i] end
    end
    pane.guide.caption = l(#near > 32 and "mo-limited" or #docks == 0 and "mo-approach" or "mo-bin")
  else
    pane.guide.caption = l("mo-build", "[item=" .. C.dock .. "]", {"item-name." .. C.dock})
  end
  local pick, old = 1, view.station_items
  local changed = not old or #old ~= #docks
  for i, dock in ipairs(docks) do
    local pos = dock.position
    local surface, text = dock.surface.name, string.format("%.1f, %.1f", pos.x, pos.y)
    if view.docks[i] ~= dock or not old or not old[i] or old[i][2] ~= surface or old[i][3] ~= text then
      changed = true
      captions[i] = l("mo-entry", surface, text)
    else
      captions[i] = old[i]
    end
    if dock == previous then pick = i end
  end
  if changed then
    view.docks, view.station_items = docks, captions
    pane.stations.items = captions
    pane.stations.visible = #docks > 0
  end
  if #docks > 0 and pane.stations.selected_index ~= pick then pane.stations.selected_index = pick end
  M.paint(player, view)
end

function M.mount(player, parent, width, height, focus)
  local panel = parent.add{type = "scroll-pane", name = "my-droids-mo", horizontal_scroll_policy = "never"}
  panel.style.horizontally_stretchable = true
  panel.style.maximal_height = height
  width = width - 28 -- inner padding and the vertical scroll bar
  local brief = panel.add{type="flow", direction="horizontal"}
  brief.style.vertical_align="center"
  brief.add{type="sprite",sprite="technology/"..C.technology,resize_to_sprite=false}.style.size=64
  text(brief, "title", l("mo-brief"), width-76)
  text(panel, "guide", "", width)
  local stations = panel.add{type = "drop-down", name = "stations"}
  stations.style.horizontally_stretchable = true
  stations.style.maximal_width = width
  text(panel, "status_line", "", width)
  text(panel, "battery", "", width)
  text(panel, "load", "", width)
  local items = {}
  for i, name in ipairs(Droid.duties) do items[i] = l("mo-duty-" .. name) end
  local directive = panel.add{type="drop-down", name="directive", items=items, selected_index=1,
    tooltip=l("mo-policy")}
  directive.style.horizontally_stretchable = true
  directive.style.maximal_width = width
  text(panel,"access","",width)
  local view = {panel = panel, docks = {}, focus=focus}
  M.refresh(player, view)
  return view
end

return M
