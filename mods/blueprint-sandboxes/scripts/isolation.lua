-- Managing the isolation state
local Isolation = {}

Isolation.none = "none"
Isolation.full = "full"

Isolation.level = Isolation.none

---@return boolean
function Isolation.IsNone()
    return Isolation.level == Isolation.none
end

---@return boolean
function Isolation.IsFull()
    return Isolation.level == Isolation.full
end

-- Ensure the value from the settings is globally available
function Isolation.StoreCurrentLevel()
    Isolation.level = storage.effectiveIsolation or settings.global[Settings.isolationLevel].value
    log("Detected isolation level: " .. Isolation.level)
end

local function KickAllPlayersFromSandboxes()
    for _, player in pairs(game.players) do
        if Sandbox.IsPlayerInsideSandbox(player) then
            Sandbox.Exit(player)
            if Sandbox.IsPlayerInsideSandbox(player) then return false end
        end
    end
    return true
end

-- Make adjustments if the isolation level changes
---@param event EventData.on_runtime_mod_setting_changed
function Isolation.OnLevelChanged(event)
    local newLevel = settings.global[Settings.isolationLevel].value
    if Isolation.level ~= newLevel then
        log("Changing isolation level: " .. Isolation.level .. " -> " .. newLevel)

        -- The setting has already changed. Keep using the old mode (also after reload)
        -- until every registered lab can move; retry on configuration or next entrance.
        storage.effectiveIsolation = Isolation.level
        if storage.pendingLabMerges or not KickAllPlayersFromSandboxes() then return false end
        local plans = {}
        for name, data in pairs(storage.labSurfaces) do
            if not data.retired then
                local surface = game.surfaces[name]
                local sandbox = storage.sandboxForces[data.sandboxForceName]
                local main = game.forces[data.forceName]
                if not (surface and main and sandbox and sandbox.forceName == main.name and storage.forces[main.name]
                    and storage.forces[main.name].sandboxForceName == data.sandboxForceName) then return false end
                local target = newLevel == Isolation.full and Force.GetOrCreateSandboxForce(main) or main
                if not Lab.PlanTransfer(plans, surface, target) then return false end
            end
        end
        if not Lab.CommitTransfers(plans) then return false end
        Isolation.level = newLevel

        -- These react to the current isolation level
        RemoteView.SyncSurfaceVisibility()
    end
    storage.effectiveIsolation = nil
    return true
end

return Isolation
