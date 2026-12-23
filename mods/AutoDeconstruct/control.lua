local autodeconstruct = require("script.autodeconstruct")
local fifo = require("script.queue")
local events = defines.events

-- Use a prime interval to avoid systematic collisions with even-numbered events.
local UPDATE_INTERVAL = 17
local ticking, watching, on_nth_tick, on_destroyed
local function update_events()
  local wanted = storage.drill_queue ~= nil and fifo.first(storage.drill_queue) ~= nil
  if wanted ~= ticking then
    script.on_nth_tick(UPDATE_INTERVAL, wanted and on_nth_tick or nil)
    ticking = wanted
  end
  local linked = storage.transit ~= nil and next(storage.transit) ~= nil
  if linked ~= watching then
    script.on_event(events.on_object_destroyed, linked and on_destroyed or nil)
    watching = linked
  end
end

on_destroyed = function(event)
  if autodeconstruct.on_destroyed(event) then update_events() end
end

on_nth_tick = function()
  autodeconstruct.process_queue()
  -- An order can synchronously queue more work.
  update_events()
end

local function initialize()
  autodeconstruct.init_globals()
  update_events()
end

local function cmd_debug(params)
  local player = params.player_index and game.get_player(params.player_index)
  if params.player_index and not player then return end
  if player and game.is_multiplayer() and not player.admin then
    player.print({"autodeconstruct-admin-only"})
    return
  end
  local cmd = params.parameter
  if not cmd or cmd == "" or cmd == "on" or cmd == "off" then
    if cmd == "on" then storage.debug = true
    elseif cmd == "off" then storage.debug = false
    else storage.debug = not storage.debug end
    game.print({storage.debug and "autodeconstruct-debug-on" or "autodeconstruct-debug-off"})
  elseif cmd == "init" then
    initialize()
    game.print({"autodeconstruct-rebuild"})
  elseif cmd == "print" then
    local text = {"autodeconstruct-search-width", storage.max_radius}
    if player then player.print(text) else log(text) end
  elseif cmd == "dump" and player then
    player.print(serpent.block(storage))
  elseif cmd == "dumplog" or cmd == "dump" then
    log(serpent.block(storage))
    if player then player.print({"autodeconstruct-logged"}) end
  elseif player then player.print({"autodeconstruct-command-help"}) end
end
commands.add_command("ad-debug", {"autodeconstruct-command-help"}, cmd_debug)

script.on_init(initialize)
script.on_load(update_events)
script.on_configuration_changed(initialize)

-- Only settings affecting drill eligibility or the prototype cache require a
-- fresh scan. Belt removal and auxiliary options are read when processing jobs.
local rebuild_for = {
  ["autodeconstruct-pipe-name"] = true,
  ["autodeconstruct-remove-fluid-drills"] = true,
  ["autodeconstruct-fluid-drill-mode"] = true,
  ["autodeconstruct-remove-wired"] = true,
  ["autodeconstruct-blacklist"] = true,
  ["autodeconstruct-ore-blacklist"] = true,
  ["autodeconstruct-build-pipes"] = true,
  ["autodeconstruct-preserve-inserter-chains"] = true,
}
script.on_event(events.on_runtime_mod_setting_changed, function(event)
  if event.setting_type == "runtime-global" and rebuild_for[event.setting] then
    autodeconstruct.init_globals(event.setting)
    update_events()
  end
end)
script.on_event(events.on_cancelled_deconstruction, function(event)
  autodeconstruct.on_cancelled_deconstruction(event)
  update_events()
end, {{filter="type", type="mining-drill"}})
script.on_event(events.on_resource_depleted, function(event)
  autodeconstruct.on_resource_depleted(event)
  -- Depletion can only append checks, never retire jobs or change watches.
  if not ticking and storage.drill_queue and fifo.first(storage.drill_queue) then update_events() end
end)

-- Global lock (thanks to eradicator!).
setmetatable(_ENV, {
  __newindex = function(_, key, value)
    error('\n\n[ER Global Lock] Запись глобальной переменной запрещена:\n'
      .. serpent.line{key=key or '<nil>',value=value or '<nil>'} .. '\n')
  end,
  __index = function(_, key)
    error('\n\n[ER Global Lock] Чтение глобальной переменной запрещено:\n'
      .. serpent.line{key=key or '<nil>'} .. '\n')
  end,
})
if script.active_mods["gvv"] then require("__gvv__.gvv")() end
