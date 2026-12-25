-- One movement intent for her follow/return loops. Replan on a moved goal or lack of progress.
local M = {}
local retry_ticks = 180

local function distance2(a, b)
  local x, y = a.x - b.x, a.y - b.y
  return x*x + y*y
end

function M.offset(position, anchor, gap)
  local x, y = position.x - anchor.x, position.y - anchor.y
  local distance = math.sqrt(x*x + y*y)
  if distance < 0.01 then x, y, distance = 1, 1, math.sqrt(2) end
  return {x = anchor.x + x / distance * gap, y = anchor.y + y / distance * gap}
end

local function command(unit, destination, radius)
  unit.commandable.set_command{type = defines.command.go_to_location, destination = destination,
    radius = radius, distraction = defines.distraction.none, pathfind_flags = {prefer_straight_paths = true}}
end

function M.go(data, destination, radius)
  data.motion = nil
  command(data.unit, destination, radius)
end

function M.track(data, anchor, radius, gap, position)
  local unit = data.unit
  position = position or unit.position
  local tick = game.tick
  local last = data.motion
  if last and last.unit == unit and last.radius == radius and last.gap == gap and distance2(anchor, last.anchor) < 1 then
    if distance2(position, last.position) >= 0.5^2 then last.position, last.tick = position, tick end
    if tick - last.tick < retry_ticks then return end
  end
  data.motion = {unit = unit, radius = radius, gap = gap, anchor = anchor, position = position, tick = tick}
  command(unit, gap and M.offset(position, anchor, gap) or anchor, radius)
end

function M.stop(data, ticks)
  data.motion = nil
  local unit = data.unit
  if unit and unit.valid then
    unit.commandable.set_command{type = defines.command.stop, ticks_to_wait = ticks or 60, distraction = defines.distraction.none}
  end
end

return M
