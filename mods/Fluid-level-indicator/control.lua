local indicators = require("fli/fli")
local picker = require("fli/fli_gui")
local blueprint = require("fli/blueprint")
local events = defines.events

local function built(event)
  indicators.place(event.entity, blueprint.mode(event.tags))
end
for _, event_id in ipairs{events.on_built_entity, events.on_robot_built_entity, events.on_space_platform_built_entity,
  events.script_raised_built, events.script_raised_revive} do
  script.on_event(event_id, built, indicators.filters)
end
script.on_event(events.on_entity_cloned, function(event)
  local source = event.source
  if not indicators.supports(source) then return end
  indicators.ensure()
  indicators.place(event.destination, storage.flitype[source.unit_number])
end, indicators.filters)

script.on_event(events.on_player_setup_blueprint, blueprint.capture)
script.on_event(events.on_blueprint_settings_pasted, blueprint.paste)
script.on_event(events.on_entity_settings_pasted, blueprint.copy)

-- The registered entity's useful_id is its unit number in 2.1. Do not remove
-- anyone on a mining attempt, a cancelled death or a neighbouring chunk deletion.
script.on_event(events.on_object_destroyed, function(event)
  if event.type ~= defines.target_type.entity then return end
  local entity = storage.flis and storage.flis[event.useful_id]
  if entity and not entity.valid then indicators.remove(event.useful_id) end
end)

local interval, limit
local function update()
  indicators.update(limit)
end
local function refresh_settings()
  limit = math.max(1, settings.global["number_of_units_to_check_per_update"].value)
  local ticks = math.max(1, settings.global["update_every_x_tick"].value)
  if interval == ticks then return end
  if interval then script.on_nth_tick(interval, nil) end
  interval = ticks
  script.on_nth_tick(interval, update)
end
refresh_settings()
script.on_event(events.on_runtime_mod_setting_changed, function(event)
  if event.setting == "update_every_x_tick" or event.setting == "number_of_units_to_check_per_update" then
    refresh_settings()
  end
end)
script.on_init(indicators.rebuild)
script.on_configuration_changed(indicators.rebuild)

script.on_event(events.on_gui_opened, function(event)
  if event.gui_type ~= defines.gui_type.entity or not indicators.supports(event.entity) then return end
  local player = game.get_player(event.player_index)
  if not player then return end
  indicators.place(event.entity)
  picker.open(player, event.entity)
end)
script.on_event(events.on_gui_selection_state_changed, function(event)
  if not (event.element and event.element.valid and event.element.name == "fli_dropdown") then return end
  indicators.ensure()
  local entity, mode = picker.selection(event)
  if entity then indicators.set(entity, mode) end
end)
script.on_event(events.on_gui_closed, function(event)
  if event.gui_type ~= defines.gui_type.entity or not storage.fli_open then return end
  local id = storage.fli_open[event.player_index]
  if not id then return end
  local player = game.get_player(event.player_index)
  local entity = event.entity
  if entity and entity.valid then
    if entity == storage.flis[id] then picker.close(player, id) end
  elseif not (player and storage.flis[id] and storage.flis[id].valid and player.opened == storage.flis[id]) then
    picker.close(player, id)
  end
end)
script.on_event({events.on_player_left_game, events.on_player_changed_force}, function(event)
  if storage.fli_open then picker.close(game.get_player(event.player_index)) end
end)
script.on_event(events.on_player_removed, function(event)
  if storage.fli_open then storage.fli_open[event.player_index] = nil end
end)
