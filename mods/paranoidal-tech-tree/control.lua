local UI=require("ui")
local Goal=require("goal")
local Toolbar=require("toolbar")
local Prefs=require("prefs")
script.on_init(function()
  storage.native_players={}; storage.native_graphs={}; storage.ptt_goals={}
  Toolbar.all()
end)
script.on_event({defines.events.on_player_created, defines.events.on_player_joined_game}, Toolbar.player)
script.on_event(defines.events.on_runtime_mod_setting_changed, function(e)
  if e.setting == "gu_button_style_setting" or e.setting == "gu_mod_enabled_perplayer"
      or e.setting == "ptt-toolbar-button" then
    Toolbar.player(e)
  end
end)
script.on_configuration_changed(function()
  UI.invalidate()
  storage.ptt_goals = storage.ptt_goals or {}
  -- Goals survive mod updates; a removed goal technology is dropped with a message.
  Goal.validate()
  Toolbar.all()
end)
script.on_event("ptt-toggle",function(e)
  local p=game.get_player(e.player_index)
  if UI.root(p) then UI.close(p) else UI.open(p) end
end)
-- The game's "focus search" key (Ctrl+F by default) puts the cursor into the tree's search field.
script.on_event("ptt-focus-search",function(e)
  local p=game.get_player(e.player_index)
  if p and UI.root(p) then UI.focus_search(p) end
end)
script.on_event(defines.events.on_gui_click,UI.click)
script.on_event(defines.events.on_gui_text_changed,UI.changed)
script.on_event(defines.events.on_gui_checked_state_changed,UI.checked)
script.on_event(defines.events.on_gui_selection_state_changed,UI.selection)
script.on_event(defines.events.on_gui_confirmed,UI.confirmed)
script.on_event(defines.events.on_gui_location_changed,UI.location)
script.on_event(defines.events.on_string_translated,UI.translated)
script.on_event(defines.events.on_player_locale_changed,UI.locale_changed)
script.on_event(defines.events.on_gui_closed,function(e)
  if e.element and e.element.valid and e.element.name=="ptt_native" then UI.close(game.get_player(e.player_index)) end
end)
script.on_event({defines.events.on_player_display_resolution_changed,defines.events.on_player_display_scale_changed},function(e)
  local p=game.get_player(e.player_index)
  if UI.root(p) then UI.close(p); UI.open(p) end
end)
script.on_event(defines.events.on_player_changed_force,function(e)
  local p=game.get_player(e.player_index)
  local was=UI.root(p)~=nil
  UI.close(p)
  storage.native_players[p.index]=nil
  if was then UI.open(p) end
end)
local function refresh(force, full_panel)
  -- Defer GUI rebuild: add_research can raise these events within a click handler.
  for _,p in pairs(force.connected_players) do
    if UI.root(p) then
      local s=UI.state(p)
      s.refresh_due=true
      if full_panel then s.full_panel_refresh=true end
    end
  end
end
script.on_event(defines.events.on_force_created,function(e) Goal.retire_force(e.force.index) end)
script.on_event(defines.events.on_forces_merged,function(e)
  Goal.on_merged(e)
  refresh(e.destination, true)
end)
script.on_event(defines.events.on_research_finished,function(e)
  UI.research_finished(e.research)
  Goal.on_finished(e)
  refresh(e.research.force, true)
end)
script.on_event(defines.events.on_research_cancelled,function(e)
  Goal.on_cancelled(e)
  refresh(e.force)
end)
script.on_event(defines.events.on_research_reversed,function(e)
  Goal.fill(e.research.force)
  refresh(e.research.force, true)
end)
script.on_event(defines.events.on_research_started,function(e) refresh(e.research.force) end)
script.on_event({defines.events.on_research_queued,defines.events.on_research_moved},function(e) refresh(e.force) end)
script.on_nth_tick(15,function()
  -- Refresh stays after every player's translation step, but most ticks have no requests.
  if not UI.tick() then return end
  for _,p in pairs(game.connected_players) do
    local s=storage.native_players and storage.native_players[p.index]
    if s and s.refresh_due then
      s.refresh_due=nil; UI.refresh(p); UI.panel(p, not s.full_panel_refresh)
      s.full_panel_refresh=nil
    end
  end
end)
script.on_event(defines.events.on_player_left_game,function(e) UI.close(game.get_player(e.player_index)) end)
script.on_event(defines.events.on_player_removed,function(e)
  Prefs.remove(e.player_index)
  -- Includes pending search translations. The retired LuaPlayer is not needed here.
  if storage.native_players then storage.native_players[e.player_index] = nil end
end)
remote.add_interface("paranoidal-tech-tree", UI.remote)
