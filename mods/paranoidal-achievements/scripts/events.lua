-- One event dispatch for the whole mod. script.on_event keeps one handler per event, so the
-- milestones and the achievements add their handlers here and control.lua registers each event once.
--   events.on(event, fn, filter): event = an id of defines.events or a custom-input name. With a filter
--   the handler shares the event with the others; the event is filtered only when every handler of
--   it has a filter (the lists are joined), so a handler must still check what it gets.
--   events.register() is called once, at the end of control.lua.

local events = {}

local handlers = {}   -- event -> list of functions, in the order they were added
local filters = {}    -- event -> joined filter list, or false when a handler takes every event
local order = {}      -- events in the order they were first added (deterministic registration)

function events.on(event, fn, filter)
  if event == nil then error("events.on: неизвестное событие") end
  local list = handlers[event]
  if not list then
    list = {}
    handlers[event] = list
    order[#order + 1] = event
  end
  list[#list + 1] = fn
  if filter == nil or #filter == 0 then
    filters[event] = false
  elseif filters[event] ~= false then
    local joined = filters[event] or {}
    for _, item in ipairs(filter) do joined[#joined + 1] = item end
    filters[event] = joined
  end
end

local function install(event)
  local list = handlers[event]
  local handler
  if #list == 1 then
    handler = list[1]
  else
    handler = function(e)
      for i = 1, #list do list[i](e) end
    end
  end
  script.on_event(event, handler, filters[event] or nil)
end

function events.register()
  for _, event in ipairs(order) do install(event) end
end

-- Only the tracker's generated events belong to this set. Never replace a
-- filtered static handler with an untrusted ID, or publish a rejected binding.
local dynamic, named_events = {}, {}
for _, id in pairs(defines.events) do named_events[id] = true end
function events.clear_dynamic()
  for event in pairs(dynamic) do script.on_event(event, nil) end
  dynamic = {}
end

function events.dynamic(event, fn)
  if type(event) ~= "number" or event <= 0 or event % 1 ~= 0 or named_events[event] or handlers[event] then
    error("Invalid tracker event: " .. tostring(event))
  end
  local list = dynamic[event]
  if not list then
    list = {}
    script.on_event(event, function(e)
      for i = 1, #list do list[i](e) end
    end)
    dynamic[event] = list
  end
  list[#list + 1] = fn
end

return events
