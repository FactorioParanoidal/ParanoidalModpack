local Settings = {}

Settings.isolationLevel = BPSB.pfx .. "isolation-level"
Settings.customLabTiles = BPSB.pfx .. "custom-lab-tiles"
Settings.allowAllTech = BPSB.pfx .. "allow-all-technology"
Settings.onlyAdminsForceReset = BPSB.pfx .. "only-admins-force-reset"
Settings.craftToCursor = BPSB.pfx .. "craft-to-cursor"
Settings.bonusInventorySlots = BPSB.pfx .. "bonus-inventory-slots"
Settings.extraMiningSpeed = BPSB.pfx .. "extra-mining-speed"
Settings.godBuilding = BPSB.pfx .. "god-building"
Settings.godAsyncTick = BPSB.pfx .. "god-async-tick"
Settings.godAsyncCreateRequestsPerTick = BPSB.pfx .. "god-async-create-per-tick"
Settings.godAsyncUpgradeRequestsPerTick = BPSB.pfx .. "god-async-upgrade-per-tick"
Settings.godAsyncDeleteRequestsPerTick = BPSB.pfx .. "god-async-delete-per-tick"
Settings.labsAbsorbPollution = BPSB.pfx .. "labs-absorb-pollution"
Settings.qualityEntityPlanners = BPSB.pfx .. "quality-entity-planners"

local function requests_and_chart(event)
    God.HandleAllSandboxRequests(event)
    RemoteView.ChartAndGenerateOccupiedSandboxes()
end

-- A loaded save may have no lastSettingForAsyncGodTick, or it can predate the current binding.
local registered_interval
function Settings.SetupConditionalHandlers()
    local interval = settings.global[Settings.godAsyncTick].value
    local chart = RemoteView.chartAllSandboxesTick
    if registered_interval and registered_interval ~= interval and registered_interval ~= chart then
        script.on_nth_tick(registered_interval, nil)
    end
    if interval == chart then
        -- The engine has one handler per interval, so sharing an interval must not replace either job.
        script.on_nth_tick(chart, requests_and_chart)
    else
        if not registered_interval or registered_interval == chart then
            script.on_nth_tick(chart, RemoteView.ChartAndGenerateOccupiedSandboxes)
        end
        script.on_nth_tick(interval, God.HandleAllSandboxRequests)
    end
    registered_interval = interval
end

---@param event EventData.on_runtime_mod_setting_changed
function Settings.OnRuntimeSettingChanged(event)
    if event.setting == Settings.isolationLevel then
        Isolation.OnLevelChanged(event)
        for _, player in pairs(game.players) do
            ToggleGUI.Update(player)
        end
    elseif event.setting == Settings.allowAllTech then
        Research.SyncAllForces()
        for _, player in pairs(game.players) do
            ToggleGUI.Update(player)
        end
    elseif event.setting == Settings.onlyAdminsForceReset then
        for _, player in pairs(game.players) do
            ToggleGUI.Update(player)
        end
    elseif event.setting == Settings.qualityEntityPlanners then
        local function rebuild(player)
            if not (player and storage.players[player.index]) then return end
            ToggleGUI.Destroy(player)
            ToggleGUI.Init(player)
            ToggleGUI.Update(player)
        end
        if event.player_index then rebuild(game.get_player(event.player_index))
        else for _, player in pairs(game.players) do rebuild(player) end end
    elseif event.setting == Settings.bonusInventorySlots or event.setting == Settings.extraMiningSpeed then
        Force.SyncAllForces()
    elseif event.setting == Settings.godAsyncTick then
        local newValue = settings.global[Settings.godAsyncTick].value
        Settings.SetupConditionalHandlers()
        storage.lastSettingForAsyncGodTick = newValue
    end
end

return Settings
