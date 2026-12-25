-- Launch facts are separate: a cargo order is not a departure, and rocket
-- throughput is a rolling hour, not a series of fixed hourly buckets.
local history = {}
local HOUR = 60 * 60 * 60

function history.prune(world, tick)
  local pods = world.cargo_pods
  if not pods then return end
  for unit, record in pairs(pods) do
    if record.tick < tick - HOUR then pods[unit] = nil end
  end
  if not next(pods) then world.cargo_pods = nil end
end

local cargo_ids
function history.prepare(entry)
  cargo_ids = cargo_ids or {}
  for _, name in ipairs(entry.params.items) do
    if prototypes.item[name] then
      local ids = cargo_ids[name]
      if not ids then ids = {}; cargo_ids[name] = ids end
      ids[#ids + 1] = entry.id
    end
  end
end

function history.capture(world, pod, inventory, force, tick)
  -- get_item_count(name) constrains quality. Cargo goals name an item, not a grade.
  local captured
  for _, stack in ipairs(inventory.get_contents()) do
    local ids = cargo_ids[stack.name]
    if ids then
      captured = captured or {}
      for _, id in ipairs(ids) do captured[id] = true end
    end
  end
  if captured then
    world.cargo_pods = world.cargo_pods or {}
    world.cargo_pods[pod.unit_number] = {tick = tick, force = force.index, ids = captured}
  elseif world.cargo_pods then
    world.cargo_pods[pod.unit_number] = nil
  end
end

function history.depart(world, pod, tick)
  local pods = world.cargo_pods
  local record = pods and pods[pod.unit_number]
  if not record then return end
  pods[pod.unit_number] = nil
  if record.tick >= tick - HOUR then return record end
end

-- Dense, chronological arrays also accept old saves. Advance a cursor instead of
-- allocating and copying the entire active window on each launch. Compact only
-- when the dead prefix is at least as large as the live suffix.
local function window(data, tick)
  local list = data.launch_ticks
  if not list then list = {}; data.launch_ticks = list end
  local first, last = data.launch_head or 1, #list
  while first <= last and list[first] <= tick - HOUR do first = first + 1 end
  if first > 1 and first - 1 >= last - first + 1 then
    local kept = last - first + 1
    for i = 1, kept do list[i] = list[first + i - 1] end
    for i = kept + 1, last do list[i] = nil end
    first = 1
  end
  data.launch_head = first
  return list, first
end

function history.count(data, tick, append)
  local list, first = window(data, tick)
  if append then list[#list + 1] = tick end
  return #list - first + 1
end

function history.merge(destination, source, tick)
  if not source.launch_ticks then return end
  local a, i = window(destination, tick)
  local b, j = window(source, tick)
  local result = {}
  while a[i] or b[j] do
    if not b[j] or (a[i] and a[i] <= b[j]) then
      result[#result + 1], i = a[i], i + 1
    else
      result[#result + 1], j = b[j], j + 1
    end
  end
  destination.launch_ticks, destination.launch_head = result, 1
end

return history
