--- Schedule tasks to be executed later.
--- ```lua
--- local flib_on_tick_n = require("__flib__.on-tick-n")
--- ```
--- @class flib_on_tick_n
local on_tick_n = {}

--- Initialize the module's script data table.
---
--- Must be called at the **beginning** of `on_init`. Can also be used to delete all current tasks.
function on_tick_n.init()
  if not storage.__flib then
    storage.__flib = {}
  end
  --- @type table<number, flib.OnTickNTasks>
  storage.__flib.on_tick_n = {}
  storage.__flib.on_tick_n_tokens = {}
  -- Do not reset the serial: callers may still hold handles from before init().
end

--- Retrieve the tasks for the given tick, if any.
---
--- Must be called **during** `on_tick`.
--- @param tick number
--- @return flib.OnTickNTasks?
function on_tick_n.retrieve(tick)
  -- Failsafe for rare cases where on_tick can fire before on_init
  if not storage.__flib or not storage.__flib.on_tick_n then
    return
  end
  local actions = storage.__flib.on_tick_n[tick]
  if actions then
    storage.__flib.on_tick_n[tick] = nil
    local tokens = storage.__flib.on_tick_n_tokens
    if tokens then tokens[tick] = nil end
    return actions
  end
end

--- Add a task to execute on the given tick.
--- @param tick number
--- @param task any The data representing this task. This can be anything except for a `function`.
--- @return flib.OnTickNTaskID ident An identifier for the task. Save this if you might remove the task before execution.
function on_tick_n.add(tick, task)
  local flib = storage.__flib
  local list = flib.on_tick_n
  local tick_list = list[tick] or {}
  list[tick] = tick_list

  local token = (flib.on_tick_n_serial or 0) + 1
  flib.on_tick_n_serial = token
  local tokens = flib.on_tick_n_tokens or {}
  flib.on_tick_n_tokens = tokens
  local tick_tokens = tokens[tick] or {}
  tokens[tick] = tick_tokens

  local index = #tick_list + 1
  tick_list[index] = task
  tick_tokens[index] = token
  return { index = index, tick = tick, token = token }
end

--- Remove a scheduled task.
--- @param ident flib.OnTickNTaskID The identifier object for the task, as returned from `on-tick-n.add`.
function on_tick_n.remove(ident)
  local flib = storage.__flib
  local tick_list = flib and flib.on_tick_n and flib.on_tick_n[ident.tick]
  if not tick_list or tick_list[ident.index] == nil then
    return false
  end

  local tick_tokens = flib.on_tick_n_tokens and flib.on_tick_n_tokens[ident.tick]
  local token = tick_tokens and tick_tokens[ident.index]
  -- Legacy tasks and handles both lack tokens. A new task never matches a legacy handle.
  if token ~= ident.token then return false end

  tick_list[ident.index] = nil
  if tick_tokens then tick_tokens[ident.index] = nil end
  -- Ticks may be scheduled far in the future. Do not retain empty buckets
  -- for cancelled work. The serial still protects a reused slot.
  if table_size(tick_list) == 0 then
    flib.on_tick_n[ident.tick] = nil
    if tick_tokens then flib.on_tick_n_tokens[ident.tick] = nil end
  end
  return true
end

--- A unique identifier for a previously added task, used in `on-tick-n.remove`.
--- @class flib.OnTickNTaskID
--- @field tick number The tick this task is scheduled for.
--- @field index number The tasks' index in the tick's `Tasks` table.
--- @field token number? A serial that distinguishes different tasks assigned to the same slot.

--- A table of tasks.
---
--- Each task can be anything that is not a function, as specified in `on-tick-n.add`.
---
--- **This is not an array, there may be gaps. Always use `pairs` to iterate this table.**
---
--- # Example
---
--- ```lua
--- event.on_tick(function(e)
---   for _, task in pairs(on_tick_n.retrieve(e.tick) or {}) do
---     if task == "say_hi" then
---       game.print("Hello there!")
---     elseif task == "order_66" then
---       for _, player in pairs(game.players) do
---         player.die()
---       end
---     end
---   end
--- end)
--- ```
--- @alias flib.OnTickNTasks table<number, any>

return on_tick_n
