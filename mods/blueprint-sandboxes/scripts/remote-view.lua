-- Code for Factorio's new Remote controller
local RemoteView = {}

RemoteView.chartAllSandboxesTick = 120

-- When initialized, setup default hidden states
function RemoteView.Init()
    RemoteView.SyncSurfaceVisibility()
end

---@param surface LuaSurface
---@param force LuaForce
local function Show(surface, force)
    force.set_surface_hidden(surface, false)
end

---@param surface LuaSurface
---@param force LuaForce
local function Hide(surface, force)
    force.set_surface_hidden(surface, true)
end

-- When requested, fully synchronize the toggled states
function RemoteView.SyncSurfaceVisibility()
    for _, force in pairs(game.forces) do
        if Sandbox.IsSandboxForce(force) then
            RemoteView.HideEverythingFromSandboxForce(force)
        else
            RemoteView.DetermineVisibilityOfAllSandboxes(force)
        end
    end
end

-- When not fully isolated, each force can see all of their own sandboxes
---@param surface LuaSurface
---@param force LuaForce
---@return boolean
local function DetermineVisibilityOfSandbox(surface, force)
    local shouldShow = not force.get_surface_hidden(surface)
    if Sandbox.IsSandbox(surface) then
        shouldShow = false
        if Isolation.IsNone() then
            local surfaceData = storage.labSurfaces[surface.name]
            if surfaceData then
                local sandboxForceData = storage.sandboxForces[surfaceData.sandboxForceName]
                if sandboxForceData and sandboxForceData.forceName == force.name then
                    shouldShow = true
                end
            end
        end
    end
    if shouldShow then Show(surface, force)
    else Hide(surface, force) end
    return shouldShow
end

-- When a Sandbox is created, hide it from everyone
---@param surface LuaSurface
function RemoteView.DetermineVisibilityForEveryone(surface)
    log("Showing/Hiding a new Sandbox for all Forces: " .. surface.name)
    for _, force in pairs(game.forces) do
        DetermineVisibilityOfSandbox(surface, force)
    end
end

-- When a Force is created, hide all Sandboxes from them
---@param force LuaForce
function RemoteView.DetermineVisibilityOfAllSandboxes(force)
    log("Showing/Hiding all Sandboxes from new Force: " .. force.name)
    for _, surface in pairs(game.surfaces) do
        DetermineVisibilityOfSandbox(surface, force)
    end
end

-- When a Surface is created, hide it from all Sandboxes
---@param surface LuaSurface
function RemoteView.HideSurfaceFromAllSandboxes(surface)
    log("Hiding a new Surface from all Sandbox Forces: " .. surface.name)
    for _, force in pairs(game.forces) do
        if Sandbox.IsSandboxForce(force) then
            Hide(surface, force)
        end
    end
end

-- When a Sandbox Force is created, hide all Surfaces from them
---@param sandboxForce LuaForce
function RemoteView.HideEverythingFromSandboxForce(sandboxForce)
    log("Hiding everything from Sandbox Force: " .. sandboxForce.name)
    for _, surface in pairs(game.surfaces) do
        Hide(surface, sandboxForce)
    end
end

---@param player LuaPlayer
---@return number The number of chunks to generate in each direction
local function CalculateChunkRadiusFromZoom(player)
    local resolution = player.display_resolution
    local tilePixels = 32 * player.zoom * player.display_density_scale
    if tilePixels <= 0 then return 8 end
    local visibleTilesWidth = resolution.width / tilePixels
    local visibleTilesHeight = resolution.height / tilePixels
    -- The API takes an integer radius, from the chunk containing the view center.
    return math.min(8, math.ceil(math.max(visibleTilesWidth, visibleTilesHeight) / 64))
end

-- Charts and generates chunks for all players in sandboxes
function RemoteView.ChartAndGenerateOccupiedSandboxes()
    local requested, charted = {}, {}
    for _, player in pairs(game.connected_players) do
        local surface = player.surface
        if Sandbox.IsSandbox(surface) then
            local p, radius = player.position, CalculateChunkRadiusFromZoom(player)
            local windows = requested[surface.index] or {}; requested[surface.index] = windows
            local key = math.floor(p.x / 32) .. ":" .. math.floor(p.y / 32) .. ":" .. radius
            if not windows[key] then
                surface.request_to_generate_chunks(p, radius)
                windows[key] = true
            end
            local forces = charted[surface.index] or {}; charted[surface.index] = forces
            if not forces[player.force.index] then
                player.force.chart_all(surface)
                forces[player.force.index] = true
            end
        end
    end
end

return RemoteView
