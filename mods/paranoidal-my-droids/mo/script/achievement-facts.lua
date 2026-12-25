-- Positive facts of a real useful sortie, not the contents somebody put in the bin.
local M = {}
local event = script.generate_event_name()
function M.get_event() return event end
function M.begin(data)
  data.achievement_cycle = {cleaned = 0, force = data.dock.force.index, surface = data.dock.surface.index}
end
function M.check_owner(data)
  local cycle = data.achievement_cycle
  if not cycle then return end
  local dock, bot = data.dock, data.bot
  if dock.valid and bot and bot.valid and dock.force.index == cycle.force and dock.surface.index == cycle.surface
      and bot.force == dock.force and bot.surface == dock.surface then return cycle end
  data.achievement_cycle = nil
end
function M.cleaned(data)
  local cycle = M.check_owner(data)
  if cycle then cycle.cleaned = cycle.cleaned + 1 end
end
function M.returned(data, success)
  local cycle = M.check_owner(data)
  if success and cycle then cycle.returned = true else data.achievement_cycle = nil end
end
function M.service(data, capacity, charging, distance)
  local cycle, dock, bot = M.check_owner(data), data.dock, data.bot
  if not (cycle and cycle.returned and cycle.cleaned > 0 and data.state == charging
    and dock and dock.valid and bot and bot.valid and bot.surface == dock.surface
    and dock.force.index == cycle.force and dock.surface.index == cycle.surface
    and data.backpack and data.backpack.valid and data.backpack.is_empty() and data.battery >= capacity) then return end
  local pos, port = bot.position, data.port
  if (pos.x - port.x)^2 + (pos.y - port.y)^2 >= distance^2 then return end
  data.achievement_cycle = nil -- consume before callbacks
  script.raise_event(event, {force_index = cycle.force, surface_index = cycle.surface,
    entity_unit_number = dock.unit_number, success = true, cleaned_count = cycle.cleaned,
    unloaded = true, charged = true})
end
return M
