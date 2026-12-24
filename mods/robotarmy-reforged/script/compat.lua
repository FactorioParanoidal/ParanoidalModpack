-- Unit Control (mod "Unit_Controll") integration: when it is active it drives the droids,
-- the squad AI is off and spawned droids are handed over through its spawn event.
local compat = {}

-- active mods cannot change while a save is running; read once instead of on every use
compat.unit_control = script.active_mods["Unit_Controll"] ~= nil

-- get_event_id also accepts native events, most of which cannot be raised.
local named_events = {}
if compat.unit_control then
  for name, id in pairs(defines.events) do named_events[id] = name end
end

-- With native AI disabled a deployment must have a handoff before it spends
-- the paid queue entry. The getter is read-only; never retry the event itself.
function compat.spawn_event()
  local interface = remote.interfaces["unit_control"]
  if not (interface and interface.get_events) then return end
  local ok, events = pcall(remote.call, "unit_control", "get_events")
  if not ok or type(events) ~= "table" then return end
  local id = events.on_unit_spawned
  if not id then return end
  local valid, resolved = pcall(script.get_event_id, id)
  if not valid or type(resolved) ~= "number" or resolved <= 0 or resolved % 1 ~= 0 then return end
  local name = named_events[resolved]
  if not name or prototypes.custom_event[name] then return resolved end
end

function compat.unit_spawned(id, droid, spawner)
  if id and droid.valid and spawner.valid then
    script.raise_event(id, {entity = droid, spawner = spawner})
  end
end

return compat
