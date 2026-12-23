-- Only the selecting player sees a squad's marks. Keep live entity targets;
-- chart positions and the changing destination are the only moving points.
local shared = require("lib.shared")
local Squad = require("script.squad")
local util = require("script.util")
local marks = {}
local LINE = {r = 0.2, g = 0.9, b = 0.2, a = 0.6}
local TEXT = {r = 0.6, g = 1, b = 0.6}

local function forget(objects, key)
  local object = objects[key]
  if object and object.valid then object.destroy() end
  objects[key] = nil
end

function marks.clear(selection)
  for key in pairs(selection.objects) do forget(selection.objects, key) end
  for key in pairs(selection.members or {}) do forget(selection.members, key) end
  selection.leader, selection.size = nil, nil
end

local function label(selection, key, player, leader, text, chart, target)
  local object = selection.objects[key]
  if not (object and object.valid) then
    selection.objects[key] = rendering.draw_text({
      text = text, target = target, surface = leader.surface, players = {player},
      color = TEXT, alignment = "center", scale = chart and 3 or 1.2,
      render_mode = chart and "chart" or nil,
    })
  else
    if chart then object.target = target end
    if selection.size ~= text[3] then object.text = text end
  end
end

local function route(objects, key, player, leader, destination, chart)
  local object = objects[key]
  local from = chart and leader.position or leader
  if object and object.valid then
    if chart then object.from = from end
    object.to = destination
  else
    objects[key] = rendering.draw_line({
      from = from, to = destination, surface = leader.surface, players = {player},
      color = LINE, width = chart and 3 or 2, dash_length = chart and 2 or 0.6,
      gap_length = chart and 1 or 0.4, render_mode = chart and "chart" or nil,
    })
  end
end

function marks.draw(player, selection, squad)
  if not selection.members then
    marks.clear(selection) -- previous saves store an array of anonymous objects
    selection.members = {}
  end
  local sprites, objects = selection.members, selection.objects
  for number, object in pairs(sprites) do
    local member = squad.members[number]
    if not member or not object.valid or not Squad.owns(squad, member) then forget(sprites, number) end
  end
  local leader
  for number, member in pairs(squad.members) do
    if Squad.owns(squad, member) then
      leader = leader or member
      if not sprites[number] then
        sprites[number] = rendering.draw_sprite({sprite = shared.selection_sprite, target = member,
          surface = squad.surface, players = {player}, x_scale = 0.5, y_scale = 0.5, render_layer = "selection-box"})
      end
    end
  end
  if not leader then marks.clear(selection); return end
  if selection.leader ~= leader.unit_number then
    for key in pairs(objects) do forget(objects, key) end
    selection.leader = leader.unit_number
  end
  local at = leader.position
  local text = {"robotarmy-gui.squad-label", squad.id, squad.size}
  label(selection, "world", player, leader, text, false, {entity = leader, offset = {0, -2.2}})
  label(selection, "map", player, leader, text, true, {at.x, at.y - 3})
  selection.size = squad.size
  local destination = Squad.destination(squad)
  if destination and util.distance2(at, destination) > 25 then
    route(objects, "line", player, leader, destination, false)
    route(objects, "path", player, leader, destination, true)
  else
    forget(objects, "line")
    forget(objects, "path")
  end
end

return marks
