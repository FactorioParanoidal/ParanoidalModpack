require("remote")
local radar = require("runtime.ground-radar")
local factions = require("runtime.factions")
local nests = require("runtime.nests")
local events = defines.events
local function active(mod, setting)
  local option = settings.startup[setting]
  return script.active_mods[mod] and option and option.value
end
-- Other enemy providers own Nauvis, but the ground radar is independent.
local paused = active("Rampant", "rampant--newEnemies")
  or active("Paranoidal-Rampant", "rampantFixed--newEnemies") or script.active_mods.enemyracemanager
local function configure(initial)
  storage.bobmods = storage.bobmods or {}
  local root = storage.bobmods
  radar.init(root)
  local state = root.enemies or {}
  root.enemies = state
  factions.configure(state)
  state.census = {}
  if not paused then nests.recount(state, initial) end
end
script.on_init(function() configure(true) end)
script.on_configuration_changed(function(event)
  local change = event.mod_changes and event.mod_changes[script.mod_name]
  if change and not change.old_version and storage.bobmods and storage.bobmods.enemies
    and storage.bobmods.enemies.census then return end -- just initialized on this map
  configure(false)
end)
script.on_load(radar.load)

-- A save made with the same mod version may not get a configuration event.
-- Never populate game state in the control chunk or on_load.
local function ready()
  local root = storage.bobmods
  if not (root and root.enemies and root.enemies.census) then configure(false) end
  return storage.bobmods.enemies
end
script.on_event(events.on_object_destroyed, function(event)
  if event.type ~= defines.target_type.entity or not event.useful_id then return end
  local root = storage.bobmods
  if not root then return end
  radar.destroyed(event.useful_id)
  if not paused and root.enemies then nests.retire(root.enemies, event.useful_id) end
end)
if not paused then
  local function listen(event, handler, filters)
    script.on_event(event, function(e) ready(); handler(e) end, filters)
  end
  listen(events.on_chunk_generated, nests.chunk)
  listen(events.on_build_base_arrived, nests.arrived)
  listen(events.on_biter_base_built, nests.built)
  local spawners = {{filter = "type", type = "unit-spawner"}}
  listen(events.on_entity_died, nests.died, spawners)
  listen(events.on_entity_cloned, nests.created, spawners)
  listen(events.script_raised_built, nests.created, spawners)
  listen(events.script_raised_revive, nests.created, spawners)
  -- No second decrement for raised destruction, death, capture or chunk
  -- deletion: all are reconciled by the registered unit number above.
  local function clear_nauvis(event)
    local surface = game.surfaces[event.surface_index]
    if not surface or surface.name ~= "nauvis" then return end
    local state = ready()
    state.faction_flags, state.census = {}, {}
    for name in pairs(state.nauvis_faction_table) do state.nauvis_faction_table[name] = 0 end
    state.nauvis_faction_unlock_table = {"basic"}
  end
  script.on_event({events.on_pre_surface_deleted, events.on_pre_surface_cleared}, clear_nauvis)
  script.on_event(events.on_surface_renamed, function(event)
    local surface = game.surfaces[event.surface_index]
    if event.old_name == "nauvis" or (surface and surface.name == "nauvis") then
      local state = ready()
      state.faction_flags = {}
      for name in pairs(state.nauvis_faction_table) do state.nauvis_faction_table[name] = 0 end
      state.nauvis_faction_unlock_table = {"basic"}
      nests.recount(state, false)
    end
  end)
end

-- Keep diagnostic commands local to their invoker (including the server).
local function command(name, handler)
  commands.add_command("bob-enemies-" .. name .. "-check", nil, function(event)
    local player = event.player_index and game.get_player(event.player_index)
    local function print_line(key, ...)
      local text = {"bob-factions." .. key, ...}
      if player then player.print(text) else rcon.print(text) end
    end
    handler(ready(), print_line, event.parameter)
  end)
end
command("unlocks", function(state, show)
  for i, group in ipairs(state.nauvis_faction_unlock_order) do
    show("group", i, group.unlock_evo, table.concat(group.factions, ", "))
  end
  show("unlocked", table.concat(state.nauvis_faction_unlock_table, ", "))
end)
command("faction-counts", function(state, show)
  for name, count in pairs(state.nauvis_faction_table) do show("count", name, count) end
end)
command("flag", function(state, show, parameter)
  local index = tonumber(parameter)
  local flag = index and state.faction_flags[index]
  if not flag then show("invalid"); return end
  show("flag", index, flag.x, flag.y, flag.tick, table.concat(flag.factions, ", "))
  show("quality", flag.quality_limit, table.concat(flag.quality_values, ", ", 1, 5), flag.quality_values[6])
end)
