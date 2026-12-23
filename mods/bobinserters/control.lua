local V = require("runtime.vectors")
local R = require("runtime.research")
local A = require("runtime.actions")
local G = require("runtime.grid")
local E = require("runtime.editor")
local events = defines.events

-- Keep the existing per-player layout and the two public position tables.
local function basic()
  storage.bobmods = storage.bobmods or {}
  local root = storage.bobmods
  root.inserters = root.inserters or {}
  root.inserters.blacklist = root.inserters.blacklist or {}
  root.logistics = root.logistics or {}
  return root
end
local function initialize_player(player)
  local root, index = basic(), player.index
  root.inserters[index] = root.inserters[index] or {}
  local preset = root.logistics[index] or {}
  root.logistics[index] = preset
  for _, key in ipairs({"enabled", "enabled2", "long_in", "long_out", "near", "show"}) do
    if preset[key] == nil then preset[key] = false end
  end
  if preset.enabled2 then preset.enabled = false end
  if not V.tiles[preset.pickup] or preset.pickup == 13 then preset.pickup = 18 end
  if not V.tiles[preset.drop] or preset.drop == 13 then preset.drop = 8 end
  if not V.offsets[preset.offset] then preset.offset = 2 end
  E.close(index)
  E.setup(player)
end
local function initialize()
  basic().inserters.active_editors = {}
  for _, player in pairs(game.players) do initialize_player(player) end
  R.fill()
  R.subscribe()
  E.subscribe()
end
script.on_init(initialize)
script.on_configuration_changed(initialize)
script.on_load(function()
  R.subscribe()
  E.subscribe()
end)
script.on_event({events.on_player_created, events.on_player_joined_game, events.on_player_changed_force}, function(event)
  local player = game.get_player(event.player_index)
  if player then initialize_player(player) end
end)
script.on_event({events.on_player_left_game, events.on_player_controller_changed, events.on_player_changed_surface}, function(event)
  E.close(event.player_index)
end)
script.on_event(events.on_player_removed, function(event)
  local index = event.player_index
  E.close(index)
  storage.bobmods.inserters[index], storage.bobmods.logistics[index] = nil, nil
end)

local function refresh_force(force)
  local root = storage.bobmods
  if not (root and root.inserters and root.logistics and force and force.valid) then return end
  for _, player in pairs(force.connected_players) do
    local index = player.index
    local session, preset = root.inserters[index], root.logistics[index]
    if session and session.gui then E.reopen(player) end
    if preset and preset.show then E.panel(player) end
  end
end
script.on_event({events.on_research_finished, events.on_research_reversed}, function(event)
  if R.relevant[event.research.name] then refresh_force(event.research.force) end
end)
script.on_event(events.on_technology_effects_reset, function(event) refresh_force(event.force) end)
script.on_event(events.on_forces_merged, function(event) refresh_force(event.destination) end)
script.on_event({events.on_player_rotated_entity, events.on_player_flipped_entity}, function(event)
  local session = storage.bobmods.inserters[event.player_index]
  if session and session.entity == event.entity then E.refresh(game.get_player(event.player_index), event.entity) end
end)
script.on_event(events.on_built_entity, function(event)
  local entity, index = event.entity, event.player_index
  local presets = storage.bobmods.logistics
  local preset = presets and presets[index]
  if preset and (preset.enabled or preset.enabled2) then A.place(game.get_player(index), entity, preset) end
  R.apply(entity)
end, R.filters)

for _, action in ipairs({"pickup-rotate", "drop-rotate", "pickup-range", "drop-range", "long", "near"}) do
  script.on_event("bob-inserter-" .. action, function(event)
    local player = game.get_player(event.player_index)
    local entity = player and player.selected
    if entity and A.shortcut(player, entity, action) then E.refresh(player, entity) end
  end)
end
script.on_event("bob-inserter-open-gui", function(event)
  local player = game.get_player(event.player_index)
  if player then E.open(player, player.selected, "center") end
end)

local function blacklist(names, value)
  local blocked = basic().inserters.blacklist
  for _, name in pairs(names) do blocked[name] = value end
end
remote.add_interface("bobinserters", {
  draw_gui = G.draw_remote,
  draw_button_position_check = function(data) G.sync(data.gui, data.position, false) end,
  draw_button_offset_check = function(data) G.sync(data.gui, data.position, true) end,
  get_position = function(data) return V.tiles[data.position] end,
  get_offset = function(data) return V.offsets[data.position] end,
  blacklist_inserter = function(name) basic().inserters.blacklist[name] = true end,
  blacklist_inserters = function(names) blacklist(names, true) end,
  unblacklist_inserters = function(names) blacklist(names, nil) end,
  get_changed_position_event_id = function() return V.changed end,
})
