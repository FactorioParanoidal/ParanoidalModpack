local UI = require('ui')
local Goal = require('goal')
local Toolbar = require('toolbar')
local Prefs = require('prefs')
local events = defines.events

-- A closed window still finishes indexing its player's search dictionary.
-- Once the last batch is submitted, replies arrive as events, not by polling.
local function step()
  if UI.tick() then return end
  storage.ptt_idle = true
  script.on_nth_tick(15, nil)
end
local function wake()
  if storage.ptt_idle then
    storage.ptt_idle = nil
    script.on_nth_tick(15, step)
  end
end
UI.set_wake(wake)
script.on_nth_tick(15, step)
script.on_load(function()
  if storage.ptt_idle then script.on_nth_tick(15, nil) end
end)
script.on_init(function()
  storage.native_players, storage.native_graphs, storage.ptt_goals = {}, {}, {}
  Toolbar.all()
end)
script.on_configuration_changed(function()
  wake()
  UI.invalidate()
  storage.ptt_goals = storage.ptt_goals or {}
  Goal.validate()
  Toolbar.all()
end)
script.on_event({events.on_player_created, events.on_player_joined_game}, function(e)
  Toolbar.player(e)
  wake()
end)
script.on_event(events.on_runtime_mod_setting_changed, function(e)
  if e.setting == 'gu_button_style_setting' or e.setting == 'gu_mod_enabled_perplayer'
      or e.setting == 'ptt-toolbar-button' then
    if e.player_index then Toolbar.player(e) else Toolbar.all() end
  end
end)
script.on_event('ptt-toggle', function(e)
  local p = game.get_player(e.player_index)
  if not p then return end
  if UI.root(p) then UI.close(p) else UI.open(p) end
end)
script.on_event('ptt-focus-search', function(e)
  local p = game.get_player(e.player_index)
  if p and UI.root(p) then UI.focus_search(p) end
end)
script.on_event(events.on_gui_click, UI.click)
script.on_event(events.on_gui_text_changed, UI.changed)
script.on_event(events.on_gui_checked_state_changed, UI.checked)
script.on_event(events.on_gui_selection_state_changed, UI.selection)
script.on_event(events.on_gui_confirmed, UI.confirmed)
script.on_event(events.on_gui_location_changed, UI.location)
script.on_event(events.on_string_translated, UI.translated)
script.on_event(events.on_player_locale_changed, UI.locale_changed)
script.on_event(events.on_gui_closed, function(e)
  if not (e.element and e.element.valid and e.element.name == UI.ROOT) then return end
  local p = game.get_player(e.player_index)
  if p and UI.root(p) == e.element then UI.close(p) end
end)
script.on_event({events.on_player_display_resolution_changed, events.on_player_display_scale_changed}, function(e)
  local p = game.get_player(e.player_index)
  if p and UI.root(p) then UI.close(p); UI.open(p) end
end)
script.on_event(events.on_player_changed_surface, function(e)
  local p = game.get_player(e.player_index)
  if p and UI.root(p) then UI.state(p).refresh_due, UI.state(p).full_panel_refresh = true, true end
end)
script.on_event(events.on_player_changed_force, function(e)
  local p = game.get_player(e.player_index)
  if not p then return end
  local was = UI.root(p) ~= nil
  UI.close(p)
  storage.native_players[p.index] = nil
  wake()
  if was then UI.open(p) end
end)
script.on_event(events.on_player_left_game, function(e)
  local p = game.get_player(e.player_index)
  if p then UI.close(p) end
end)
script.on_event(events.on_player_removed, function(e)
  Prefs.remove(e.player_index)
  if storage.native_players then storage.native_players[e.player_index] = nil end
end)
script.on_event(events.on_force_created, function(e) Goal.retire_force(e.force.index) end)
script.on_event(events.on_force_reset, function(e)
  Goal.retire_force(e.force.index)
  UI.refresh_force(e.force)
  wake()
end)
script.on_event(events.on_forces_merged, function(e)
  Goal.on_merged(e)
  UI.refresh_force(e.destination)
  wake()
end)
-- add_research and queue writes can raise nested callbacks. Only set flags
-- here; the initiating click or the next active UI step consumes them once.
script.on_event(events.on_research_finished, function(e)
  local force = e.research.force
  UI.research_finished(e.research)
  Goal.on_finished(e)
  if force.valid then UI.refresh_force(force) end
end)
script.on_event(events.on_research_cancelled, function(e)
  Goal.on_cancelled(e)
  if e.force.valid then UI.refresh_force(e.force, true) end
end)
script.on_event(events.on_research_reversed, function(e)
  local force = e.research.force
  Goal.fill(force)
  if force.valid then UI.refresh_force(force) end
end)
script.on_event(events.on_research_started, function(e) UI.refresh_force(e.research.force, true) end)
script.on_event({events.on_research_queued, events.on_research_moved}, function(e) UI.refresh_force(e.force, true) end)
script.on_event(events.on_technology_effects_reset, function(e) UI.refresh_force(e.force) end)
remote.add_interface('paranoidal-tech-tree', UI.remote)
