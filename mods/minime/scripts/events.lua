local events = {}
local crafting = require("scripts.crafting-queue")
local ids = {}
local handlers = {}
local filters = {
  on_entity_died = {{filter = "type", type = "character"}},
  on_post_entity_died = {{filter = "type", type = "character"}},
  on_pre_player_mined_item = {{filter = "type", type = "character-corpse"}},
}

minime.optional_events = {shortcut = {on_lua_shortcut = minime_player.on_lua_shortcut}}
minime.minime_event_ids = {}
for _, name in ipairs(minime.custom_events) do
  local id = defines.events[name]
  if id then
    minime.minime_event_ids[name] = id
    minime.event_names[id] = name
  end
end

local function player_left(event)
  minime_gui.remove_gui(event.player_index)
end

local function include_external(interface, getter, key, handler)
  local ok, id = pcall(minime.remote_call, interface, getter)
  if ok and id == nil then return end
  if ok then ok, id = pcall(script.get_event_id, id) end
  if not ok or type(id) ~= "number" or id <= 0 or id % 1 ~= 0 or minime.event_names[id] then
    log("minime: skipped " .. interface .. "." .. getter .. ": " .. tostring(id))
    return
  end
  ids[key] = id
  minime.event_names[id] = key
  handlers[key] = handler
end

-- Handler functions and generated event IDs are local. Rebuild them on load
-- without changing the saved subscription flags or pending mining records.
function events.get_event_handlers()
  -- Configuration changes can replace or withdraw a provider after on_load.
  for key, id in pairs(ids) do
    if type(id) == "number" and minime.event_names[id] == key then
      script.on_event(id, nil)
      minime.event_names[id] = nil
    end
  end
  ids = {}
  handlers = {
    on_player_joined_game = minime_player.on_player_joined_game,
    on_cutscene_cancelled = minime_player.on_player_joined_game,
    on_cutscene_finished = minime_player.on_player_joined_game,
    on_player_respawned = minime_player.init_player,
    on_pre_surface_deleted = minime_surfaces.on_pre_surface_deleted,
    on_surface_deleted = minime_surfaces.on_surface_deleted,
    on_pre_player_died = minime_player.backup_player,
    on_pre_player_left_game = minime_player.on_pre_player_left_game,
    on_player_gun_inventory_changed = minime_player.update_gun_inventory,
    on_pre_player_removed = minime_player.remove_player,
    on_player_changed_force = minime_forces.on_player_changed_force,
    on_forces_merged = minime_forces.on_forces_merged,
    on_force_created = minime_forces.on_force_created_or_reset,
    on_force_reset = minime_forces.on_force_created_or_reset,
    on_player_armor_inventory_changed = minime_player.update_armor,
    on_entity_logistic_slot_changed = minime_player.update_logistic_slots,
    on_entity_color_changed = minime_player.update_character_color,
    on_player_died = minime_corpse.on_player_died,
    on_entity_died = minime_corpse.on_entity_died,
    on_post_entity_died = minime_corpse.on_post_entity_died,
    on_character_corpse_expired = minime_corpse.remove_corpse_data,
    on_pre_player_mined_item = minime_corpse.on_pre_mined,
    on_runtime_mod_setting_changed = minime_player.on_runtime_mod_setting_changed,
    on_pre_player_toggled_map_editor = minime_character.on_pre_player_toggled_map_editor,
    on_player_toggled_map_editor = minime_character.on_player_toggled_map_editor,
    on_player_controller_changed = minime_character.on_player_controller_changed,
    on_player_cancelled_crafting = crafting.on_cancelled,
  }
  if mod.minime_pending_mines then script.on_event(defines.events.on_tick, minime_corpse.finish_mining) end
  if minime.character_selector then
    handlers.on_player_left_game = player_left
    handlers.on_gui_click = minime_gui.on_gui_click
    handlers.on_gui_selection_state_changed = minime_gui.on_gui_selection_state_changed
    handlers.on_gui_checked_state_changed = minime_gui.on_gui_checked_state_changed
    local input = minime.toggle_gui_input_shortcut_name
    handlers[input], ids[input], minime.event_names[input] = minime_player.on_custom_input, input, input
  end

  include_external("RPG", "get_on_player_updated_status", "on_player_updated_status_RPGsystem", minime_player.backup_player)
  if remote.interfaces["space-exploration"] then
    include_external("space-exploration", "get_on_player_respawned_event", "SE_custom_event_on_player_respawned", minime_player.init_player)
    include_external("space-exploration", "get_on_remote_view_started_event", "SE_custom_event_remote_view_started", minime_character.SE_remote_view_started)
    include_external("space-exploration", "get_on_remote_view_stopped_event", "SE_custom_event_remote_view_stopped", minime_character.SE_remote_view_stopped)
  end
  if minime.is_debug then
    local function trace(event) minime.show("event", event) end
    handlers.script_raised_teleported = trace
    for name in pairs(minime.minime_event_ids) do handlers[name] = trace end
  end
end

local function traced(callback)
  return function(event)
    minime.entered_event(event)
    callback(event)
    minime.entered_event(event, "leave")
  end
end

function events.attach_events(list)
  for name, callback in pairs(list or handlers) do
    local id = ids[name] or defines.events[name]
    script.on_event(id, minime.is_debug and traced(callback) or callback, filters[name])
  end
end

function events.detach_events(list)
  if not list then
    script.on_event(defines.events.on_tick, nil)
    script.on_event(defines.events.on_player_created, nil)
    script.on_event(defines.events.on_lua_shortcut, nil)
  end
  for name in pairs(list or handlers) do script.on_event(ids[name] or defines.events[name], nil) end
end

return events
