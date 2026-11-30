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
  local status, charge, body
  if valid then status, charge, body = Droid.inspect(dock) end
  pane.status_line.visible = not not valid
  pane.status_line.caption = status or l(valid and (body and "mo-online" or "mo-no-body") or "mo-no-body")
  pane.battery.visible = charge ~= nil
  if charge then pane.battery.caption = l("mo-charge", math.floor(math.max(0, math.min(1, charge)) * 100 + 0.5)) end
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
    if U.near(player, selected) and selected.name == C.dock then docks[1] = selected end
    for i = 1, math.min(32, #near) do
      if near[i] ~= docks[1] then docks[#docks + 1] = near[i] end
    end
    pane.guide.caption = l(#near > 32 and "mo-limited" or #docks == 0 and "mo-approach" or "mo-bin")
  else
    pane.guide.caption = l("mo-build", "[item=" .. C.dock .. "]", {"item-name." .. C.dock})
  end
  local pick = 1
  for i, dock in ipairs(docks) do
    captions[i] = l("mo-entry", dock.surface.name, string.format("%.1f, %.1f", dock.position.x, dock.position.y))
    if dock == previous then pick = i end
  end
  view.docks = docks
  pane.stations.items = captions
  if #docks > 0 then pane.stations.selected_index = pick end
  pane.stations.visible = #docks > 0
  M.paint(player, view)
end

function M.mount(player, parent, width)
  local panel = parent.add{type = "flow", name = "my-droids-mo", direction = "vertical"}
  panel.style.horizontally_stretchable = true
  text(panel, "guide", "", width)
  panel.add{type = "drop-down", name = "stations"}.style.horizontally_stretchable = true
  text(panel, "status_line", "", width)
  text(panel, "battery", "", width)
  local view = {panel = panel, docks = {}}
  M.refresh(player, view)
  return view
end

return M
