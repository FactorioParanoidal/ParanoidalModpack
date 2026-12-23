-- Required by basically everything immediately
BPSB = require("scripts.bpsb")
Settings = require("scripts.settings")
Queue = require("scripts.queue")

-- Required by some
Isolation = require("scripts.isolation")
EditorExtensionsCheats = require("scripts.editor-extensions-cheats")
Permissions = require("scripts.permissions")
RemoteView = require("scripts.remote-view")

-- Required, but not ordered importantly
Init = require("scripts.init")
Chat = require("scripts.chat")
Controllers = require("scripts.controllers")
Equipment = require("scripts.equipment")
Factorissimo = require("scripts.factorissimo")
Force = require("scripts.force")
God = require("scripts.god")
Inventory = require("scripts.inventory")
Lab = require("scripts.lab")
Research = require("scripts.research")
SelectionPlanner = require("scripts.selection-planner")
Teleport = require("scripts.teleport")
Sandbox = require("scripts.sandbox")
SpaceExploration = require("scripts.space-exploration")

-- GUIs, they likely depend on the above
SurfacePropsGUI = require("scripts.surface-props-gui")
ToggleGUI = require("scripts.toggle-gui")

require('scripts.remote-interface')
local BaseAlerts = require("scripts.base-alerts")

-- Initializations

script.on_init(function()
    Init.FirstTimeInit()
    Isolation.StoreCurrentLevel()
    Settings.SetupConditionalHandlers()
    SurfacePropsGUI.InitPresets()
    RemoteView.Init()
end)

script.on_event(defines.events.on_player_created, function(event)
    local player = game.players[event.player_index]
    Force.Init(player.force --[[@as LuaForce]])
    Init.Player(player)
    BaseAlerts.Refresh(player)
end)

script.on_event(defines.events.on_player_joined_game, function(event)
    local player = game.get_player(event.player_index)
    BaseAlerts.Refresh(player)
    Sandbox.ReturnPendingInventory(player)
end)

script.on_event(defines.events.on_player_left_game, function(event)
    BaseAlerts.Leave(event.player_index)
end)

script.on_event(defines.events.on_player_removed, function(event)
    BaseAlerts.Leave(event.player_index, true)
    Lab.TryRetired()
    local playerData = storage.players[event.player_index]
    if not playerData then return end
    Lab.RetirePrivate(playerData)
    if playerData.sandboxInventory then
        playerData.sandboxInventory.destroy()
    end
    Inventory.RetireReturns(playerData, event.player_index)
    storage.players[event.player_index] = nil
end)

script.on_event(defines.events.on_force_created, function(event)
    Force.Init(event.force)
    if Sandbox.IsSandboxForce(event.force) then
        RemoteView.HideEverythingFromSandboxForce(event.force)
    else
        RemoteView.DetermineVisibilityOfAllSandboxes(event.force)
    end
end)

-- Conditional Event Listeners

script.on_load(function()
    Settings.SetupConditionalHandlers()
    Isolation.StoreCurrentLevel()
    SurfacePropsGUI.InitPresets()
    BaseAlerts.OnLoad()
end)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
    Settings.OnRuntimeSettingChanged(event)
    if event.setting == Settings.isolationLevel then BaseAlerts.RefreshAll() end
end)

-- Important Game Events

script.on_configuration_changed(function(event)
    Force.RetryLabMerges()
    if storage.effectiveIsolation then Isolation.OnLevelChanged() end
    Lab.TryRetired()
    for _, player in pairs(game.players) do
        ToggleGUI.Destroy(player)
        ToggleGUI.Init(player)
        SurfacePropsGUI.Destroy(player)
    end
    Research.SyncAllForces()
    for _, force in pairs(game.forces) do
        if Sandbox.IsSandboxForce(force) then
            Research.EnableSandboxSpecificResearchIfNecessary(force)
        end
    end
    for _, surface in pairs(game.surfaces) do
        if Sandbox.IsSandbox(surface) then
            Lab.ExcludeFromMods(surface)
        end
    end
    BaseAlerts.RefreshAll()
end)

script.on_event(defines.events.on_player_changed_force, function(event)
    local player = game.players[event.player_index]
    Force.Init(player.force --[[@as LuaForce]])
    Sandbox.OnPlayerForceChanged(player)
    BaseAlerts.Refresh(player)
end)

script.on_event(defines.events.on_forces_merging, Force.BeginLabMerge)
script.on_event(defines.events.on_forces_merged, function(event)
    Force.Init(event.destination)
    if not Force.RetryLabMerges() then log("Blueprint Sandboxes: lab ownership transfer pending") end
    BaseAlerts.RefreshAll()
end)

script.on_event(defines.events.on_player_promoted, function(event)
    local player = game.players[event.player_index]
    ToggleGUI.Update(player)
end)

script.on_event(defines.events.on_player_demoted, function(event)
    local player = game.players[event.player_index]
    ToggleGUI.Update(player)
end)

script.on_event(defines.events.on_console_chat, Chat.OnChat)

script.on_event(defines.events.on_research_finished, Research.OnResearched)
script.on_event(defines.events.on_research_reversed, Research.OnResearched)
script.on_event({defines.events.on_research_moved, defines.events.on_research_queued,
    defines.events.on_research_cancelled}, Research.OnResearchReordered)
script.on_event(defines.events.on_research_started, Research.OnResearchStarted)
script.on_event(defines.events.on_technology_effects_reset, Force.OnTechnologyEffectsReset)

script.on_event(defines.events.on_player_controller_changed, function(event)
    local player = game.players[event.player_index]
    ToggleGUI.Update(player)
    Sandbox.ReturnPendingInventory(player)
end)

script.on_event(defines.events.on_player_changed_surface, function(event)
    local player = game.players[event.player_index]
    Sandbox.OnPlayerSurfaceChanged(player, event.surface_index)
    Lab.TryRetired()
    ToggleGUI.Update(player)
    BaseAlerts.Refresh(player)
end)

script.on_event(defines.events.on_surface_created, function(event)
    local surface = game.surfaces[event.surface_index]
    RemoteView.HideSurfaceFromAllSandboxes(surface)

    if not Sandbox.IsSandbox(surface) then
        return
    end
    RemoteView.DetermineVisibilityForEveryone(surface)
    if Lab.Registered(surface) and Lab.AfterCreate(surface) then Lab.Equip(surface) end
end)

script.on_event(defines.events.on_surface_cleared, function(event)
    local surface = game.surfaces[event.surface_index]
    local owner = Lab.Registered(surface)
    if not owner then return end
    -- Retire pre-reset requests only after the engine actually cleared the lab.
    owner.orderEpoch = (owner.orderEpoch or 0) + 1
    Lab.Equip(surface)
end)

script.on_event(defines.events.on_pre_surface_deleted, function(event)
    local surface = game.surfaces[event.surface_index]
    Lab.ReleaseLab(surface.name)
    for _, playerData in pairs(storage.players) do
        if playerData.lastSandboxPositions then playerData.lastSandboxPositions[surface.name] = nil end
        if playerData.preSandboxSurfaceName == surface.name then
            playerData.preSandboxSurfaceName = nil
        end
        if playerData.preSandboxRemoteSurfaceName == surface.name then
            playerData.preSandboxRemoteSurfaceName = nil
            playerData.preSandboxRemotePosition = nil
            playerData.preSandboxRemoteCenteredOn = nil
        end
    end
end)

script.on_event(defines.events.on_surface_renamed, function(event)
    local surface = game.surfaces[event.surface_index]
    Lab.Rename(event.old_name, surface)
    for _, playerData in pairs(storage.players) do
        if playerData.preSandboxSurfaceName == event.old_name then
            playerData.preSandboxSurfaceName = surface.name
        end
        if playerData.preSandboxRemoteSurfaceName == event.old_name then
            playerData.preSandboxRemoteSurfaceName = surface.name
        end
    end
end)

script.on_event(defines.events.on_marked_for_deconstruction, God.OnMarkedForDeconstruct)
script.on_event(defines.events.on_marked_for_upgrade, God.OnMarkedForUpgrade)
for _, event in ipairs({defines.events.on_built_entity, defines.events.on_robot_built_entity,
        defines.events.on_space_platform_built_entity, defines.events.script_raised_built,
        defines.events.script_raised_revive, defines.events.on_entity_cloned, defines.events.script_raised_teleported}) do
    script.on_event(event, God.OnBuiltEntity, God.onBuiltEntityFilters)
end
script.on_event(defines.events.on_player_crafted_item, God.OnPlayerCraftedItem)
script.on_event(defines.events.on_player_main_inventory_changed, God.OnInventoryChanged)

script.on_event(defines.events.on_player_selected_area, SelectionPlanner.OnAreaSelected)
script.on_event(defines.events.on_player_alt_selected_area, SelectionPlanner.OnAreaSelected)
script.on_event(defines.events.on_player_reverse_selected_area, SelectionPlanner.OnAreaSelected)
script.on_event(defines.events.on_player_alt_reverse_selected_area, SelectionPlanner.OnAreaSelected)

-- Shortcuts

script.on_event(ToggleGUI.toggleShortcut, ToggleGUI.OnToggleShortcut)
script.on_event(defines.events.on_lua_shortcut, ToggleGUI.OnToggleShortcut)

---@param event EventData.CustomInputEvent
script.on_event(SurfacePropsGUI.cancel, function(event)
    local player = game.players[event.player_index]
    if SurfacePropsGUI.IsOpen(player) then
        SurfacePropsGUI.Destroy(player)
    end
end)

---@param event EventData.CustomInputEvent
script.on_event(SurfacePropsGUI.confirm, function(event)
    local player = game.players[event.player_index]
    if SurfacePropsGUI.IsOpen(player) then
        SurfacePropsGUI.Confirm(player, true)
    end
end)

-- GUI
script.on_event(defines.events.on_gui_closed, SurfacePropsGUI.OnClosed)
---@param event EventData.on_gui_click
script.on_event(defines.events.on_gui_click, function (event)
    if not event.element.valid then return end
    if ToggleGUI.OnGuiClick(event) or not event.element.valid then return end
    if SurfacePropsGUI.OnGuiClick(event) or not event.element.valid then return end
    if not BaseAlerts.OnClick(event) and event.element.valid then SelectionPlanner.OnGuiClick(event) end
end)
---@param event EventData.on_gui_selection_state_changed
script.on_event(defines.events.on_gui_selection_state_changed, function (event)
    if not event.element.valid then return end
    local _ = ToggleGUI.OnGuiDropdown(event) or SurfacePropsGUI.OnGuiDropdown(event)
end)
script.on_event(defines.events.on_gui_elem_changed, SelectionPlanner.OnPrototypeSelected)
script.on_event(defines.events.on_gui_checked_state_changed, function(event)
    if not BaseAlerts.OnChecked(event) then ToggleGUI.OnGuiChecked(event) end
end)
