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
            if not Sandbox.Exit(player) or Sandbox.IsPlayerInsideSandbox(player) then return false end
        end
        local data = storage.players[player.index]
        -- A factory interior may share a non-lab surface. It still belongs
        -- to the active session and the player must leave it first.
        if data and (data.pendingControllerReturn or data.entryPending or data.insideSandbox) then return false end
    end
    return true
end

-- Make adjustments if the isolation level changes
---@param event EventData.on_runtime_mod_setting_changed
local function applyLevel()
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

local changing
function Isolation.OnLevelChanged(event)
    if changing then return false end
    changing = true
    local applied = applyLevel()
    changing = nil
    if Isolation.level ~= settings.global[Settings.isolationLevel].value then
        storage.effectiveIsolation = Isolation.level
        return false
    end
    return applied
end

return Isolation
