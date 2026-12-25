-- Managing the Research of each Force's Sandboxes
local Research = {}

-- Set a Force's Sandboxes Research equal to that of the Force's (or all research)
---@param originalForce LuaForce
---@param sandboxForce LuaForce
function Research.Sync(originalForce, sandboxForce)
    if settings.global[Settings.allowAllTech].value then
        sandboxForce.research_all_technologies()
        log("Researching everything for: " .. sandboxForce.name)
    else
        -- Paranoidal: the old single pass wrote `level` unconditionally (writing it re-researches
        -- a level-based technology only up to the previous level, i.e. it can unresearch it) and
        -- copied `researched` in arbitrary order, so after "Unlock all" -> off the Sandbox could
        -- lose almost the whole tree. Now: unresearch first, then levels (only multi-level and only
        -- if different), then research; repeat while anything still differs (cascades).
        local techs = sandboxForce.technologies
        local original = originalForce.technologies
        for pass = 1, 5 do
            local changed = false
            for name, sandboxTech in pairs(techs) do
                local originalTech = original[name]
                if originalTech and sandboxTech.researched and not originalTech.researched then
                    sandboxTech.researched = false
                    changed = true
                end
            end
            for name, sandboxTech in pairs(techs) do
                local originalTech = original[name]
                local proto = sandboxTech.prototype
                if originalTech and proto.max_level > proto.level and sandboxTech.level ~= originalTech.level then
                    sandboxTech.level = originalTech.level
                    changed = true
                end
            end
            for name, sandboxTech in pairs(techs) do
                local originalTech = original[name]
                if originalTech and originalTech.researched and not sandboxTech.researched then
                    sandboxTech.researched = true
                    changed = true
                end
            end
            if not changed then break end
            if pass == 5 then
                log("Research.Sync did not converge for: " .. sandboxForce.name)
            end
        end
        log("Copied all Research from: " .. originalForce.name .. " -> " .. sandboxForce.name)
    end
end

-- Set a Force's Sandboxes Research Queue equal to that of the Force's
---@param originalForce LuaForce
---@param sandboxForce LuaForce
function Research.SyncQueue(originalForce, sandboxForce)
    local current = sandboxForce.research_queue
    if settings.global[Settings.allowAllTech].value then
        if current[1] then sandboxForce.research_queue = nil end
        return
    end
    local desired = originalForce.research_queue
    local same = #desired == #current
    if same then
        for i, tech in ipairs(desired) do
            if current[i].name ~= tech.name then same = false; break end
        end
    end
    if same then return end
    local names = {}
    for i, tech in ipairs(desired) do names[i] = tech.name end
    sandboxForce.research_queue = names
end

-- Check if any Players on a Force are inside of a Sandbox
---@param force LuaForce
---@return boolean
local function IsAnyPlayerInSandbox(force)
    local anyPlayersInSandbox = false
    for _, player in pairs(force.players) do
        if Sandbox.IsPlayerInsideSandbox(player) then
            anyPlayersInSandbox = true
            break
        end
    end
    return anyPlayersInSandbox
end

local sandboxRecipes = {"loader", "fast-loader", "express-loader", "turbo-loader", "heat-interface",
    "electric-energy-interface", "infinity-chest", "infinity-pipe", "infinity-cargo-wagon"}
local function setRecipes(force, enabled)
    local recipes = force.recipes
    for _, id in ipairs(sandboxRecipes) do
        local recipe = recipes[BPSB.pfx .. id]
        if recipe and recipe.enabled ~= enabled then recipe.enabled = enabled end
    end
    if enabled then EditorExtensionsCheats.EnableTestingRecipes(force)
    else EditorExtensionsCheats.DisableTestingRecipes(force) end
end

function Research.EnableSandboxSpecificResearchIfNecessary(force)
    if IsAnyPlayerInSandbox(force) then setRecipes(force, true) end
end

function Research.DisableSandboxSpecificResearchIfNecessary(force)
    if not IsAnyPlayerInSandbox(force) then setRecipes(force, false) end
end

-- For all Forces with Sandboxes, Sync their Research
function Research.SyncAllForces()
    for _, force in pairs(game.forces) do
        -- Paranoidal: skip instead of `return`, which stopped at the first force without a Sandbox
        if not Sandbox.IsSandboxForce(force) then
            local sandboxForce = Force.GetSandboxForce(force)
            if sandboxForce then
                Research.Sync(force, sandboxForce)
                Research.SyncQueue(force, sandboxForce)
            end
        end
    end
    -- Paranoidal: re-copy the force bonuses (they are left unsynced while everything is unlocked)
    Force.SyncAllForces()
end

-- As a Force's Research Queue changes, keep the Force's Sandboxes in-sync
---@param event EventData.on_research_moved
function Research.OnResearchReordered(event)
    if settings.global[Settings.allowAllTech].value then return end
    if Sandbox.IsSandboxForce(event.force) then return end
    local sandboxForce = Force.GetSandboxForce(event.force)
    if not sandboxForce then return end
    log("Research queue reordered: " .. event.force.name .. " -> " .. sandboxForce.name)
    Research.SyncQueue(event.force, sandboxForce)
end

-- As a Force's Research changes, keep the Force's Sandboxes in-sync
---@param event EventData.on_research_finished | EventData.on_research_reversed
function Research.OnResearched(event)
    if settings.global[Settings.allowAllTech].value then return end
    local force = event.research.force
    if Sandbox.IsSandboxForce(force) then return end
    local sandboxForce = Force.GetSandboxForce(force)
    if not sandboxForce then return end
    log("New Research: " .. event.research.name .. " from " .. force.name .. " -> " .. sandboxForce.name)
    local sandboxTech = sandboxForce.technologies[event.research.name]
    local normalTech = force.technologies[event.research.name]
    -- Writing level can itself un-research the last level of a finite series.
    if sandboxTech.level ~= normalTech.level then sandboxTech.level = normalTech.level end
    if sandboxTech.researched ~= normalTech.researched then sandboxTech.researched = normalTech.researched end
    if event.name == defines.events.on_research_finished then
        sandboxForce.play_sound {path = "utility/research_completed"}
    end
    Research.SyncQueue(force, sandboxForce)
end

-- As a Force's Research Queue changes, show it in the Force's Sandboxes
---@param event EventData.on_research_started
function Research.OnResearchStarted(event)
    if settings.global[Settings.allowAllTech].value then return end
    local force = event.research.force
    if Sandbox.IsSandboxForce(force) then return end
    local sandboxForce = Force.GetSandboxForce(force)
    if not sandboxForce then return end
    log("New Research Queued: " .. event.research.name .. " from " .. force.name .. " -> " .. sandboxForce.name)
    Research.SyncQueue(force, sandboxForce)
end

return Research
