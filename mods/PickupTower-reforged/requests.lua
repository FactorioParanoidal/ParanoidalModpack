-- Live circuit budget for one scan. Do not retain signals or inventory counts.
local EXACT = {type = "virtual", name = require("shared").exact_signal}
local RED, GREEN = defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green

local function connected(chest, id)
  local wire = chest.get_wire_connector(id, false)
  return wire and wire.real_connection_count > 0
end

-- A broadcast already includes the chest once per enabled output colour.
-- Add the missing debit when muted, or cancel the duplicate on two outputs.
local function stock_correction(chest, red, green)
  local behavior = chest.get_control_behavior()
  if not (behavior and behavior.read_contents) then return -1 end
  local outputs = behavior.output_networks
  local copies = 0
  if red and not (outputs and outputs.red == false) then copies = copies + 1 end
  if green and not (outputs and outputs.green == false) then copies = copies + 1 end
  return copies - 1
end

-- Shared mode has one number per name. Only exact mode needs a second table.
-- Only a negative item signal can open a bucket; stock alone never creates one.
local function adjust(map, exact, item, amount, create)
  local key = item.name
  if exact then
    local group = map[key]
    if not group then
      if not create then return 0 end
      group = {}
      map[key] = group
    end
    local q = item.quality or "normal" -- SignalID default, not a transfer quality
    map, key = group, type(q) == "string" and q or q.name
  end
  local old = map[key]
  if not old and not create then return 0 end
  local value = (old or 0) + amount
  map[key] = value
  if value > 0 then return old and old > 0 and 0 or 1 end
  return old and old > 0 and -1 or 0
end

local function apply(map, exact, signals, negative)
  local change = 0
  for i = 1, signals and #signals or 0 do
    local s = signals[i]
    local id = s.signal
    if (s.count < 0) == negative and (not id.type or id.type == "item") and id.name then
      change = change + adjust(map, exact, id, -s.count, negative)
    end
  end
  return change
end

-- No wire: no filter. A wired network with no outstanding requests returns 0.
return function(chest, inv)
  local red, green = connected(chest, RED), connected(chest, GREEN)
  if not red and not green then return end
  -- Keep colours separate: a real request on one may cancel the duplicated
  -- chest signal on the other. An empty network must still fail closed.
  local a = red and chest.get_signals(RED)
  local b = green and chest.get_signals(GREEN)
  if not (a or b) then return nil, 0 end
  local exact = chest.get_signal(EXACT, RED, GREEN) > 0
  local map = {}
  local pending = apply(map, exact, a, true) + apply(map, exact, b, true)
  if pending == 0 then return nil, 0 end
  local correction = stock_correction(chest, red, green)
  if correction ~= 0 then
    local contents = inv.get_contents()
    for i = 1, #contents do
      local item = contents[i]
      pending = pending + adjust(map, exact, item, correction * item.count, false)
    end
  end
  pending = pending + apply(map, exact, a, false) + apply(map, exact, b, false)
  return map, pending, exact
end
