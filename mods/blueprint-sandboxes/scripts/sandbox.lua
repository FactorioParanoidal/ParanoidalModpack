-- Managing multiple Sandboxes for each Player/Force
local Sandbox = {}
local restoringInventory = {} -- Controller and inventory events can arrive during a handoff.

function Sandbox.IsRestoringInventory(playerIndex)
    return restoringInventory[playerIndex] == true
end

Sandbox.pfx = BPSB.pfx .. "sb-"
local pfxLength = string.len(Sandbox.pfx)

-- GUI Dropdown items for Sandboxes
Sandbox.choices = {
    { "sandbox." .. Sandbox.pfx .. "player-lab" },
    { "sandbox." .. Sandbox.pfx .. "force-lab" },
}

-- Constants to represent indexes for Sandbox.choices
Sandbox.player = 1
Sandbox.force = 2

-- A unique per-Force Sandbox Name
---@param force LuaForce
function Sandbox.NameFromForce(force)
    return Sandbox.pfx .. "f-" .. force.name
end

-- Whether the Force is specific to Blueprint Sandboxes
---@param force LuaForce
function Sandbox.IsSandboxForce(force)
    return string.sub(force.name, 1, pfxLength) == Sandbox.pfx
end

-- Whether something is any type of Sandbox
function Sandbox.IsSandbox(thingWithName)
    return Lab.IsLab(thingWithName)
end

-- Whether something is any type of Sandbox
---@param player LuaPlayer
function Sandbox.IsPlayerInsideSandbox(player)
    return Sandbox.IsSandbox(player.surface)
end

-- Whether a Sandbox choice is allowed
function Sandbox.IsEnabled(selectedSandbox)
    if selectedSandbox == Sandbox.player then
        return true
    elseif selectedSandbox == Sandbox.force then
        return true
    else
        log("Impossible Choice for Sandbox: " .. selectedSandbox)
        return false
    end
end

-- Which Surface Name to use for this Player based on their Selected Sandbox
---@param player LuaPlayer
---@return LuaSurface | nil
function Sandbox.GetOrCreateSandboxSurface(player)
    local playerData = storage.players[player.index]
    if playerData.pendingControllerReturn or playerData.entryPending or restoringInventory[player.index] then return end
    local pending = storage.pendingLabMerges
    if pending and (pending[playerData.forceName] or storage.effectiveIsolation) then
        Force.RetryLabMerges()
        if pending[playerData.forceName] then return end
    end
    if storage.effectiveIsolation and not Isolation.OnLevelChanged() then return end
    if playerData.pendingMainForce then
        local main = player.force
        if Sandbox.IsSandboxForce(main) or not Sandbox.RecordMainForce(player, main) then return end
    end

    if playerData.selectedSandbox == Sandbox.player
    then
        local main = game.forces[playerData.forceName]
        if not main or not Lab.RebindPrivate(playerData.labName, main, playerData.sandboxForceName) then return end
        return Lab.GetOrCreateSurface(playerData.labName, playerData.forceName, playerData.sandboxForceName)
    elseif playerData.selectedSandbox == Sandbox.force
    then
        local sandboxForceData = storage.sandboxForces[playerData.sandboxForceName]
        if not sandboxForceData or sandboxForceData.forceName ~= playerData.forceName then return end
        return Lab.GetOrCreateSurface(sandboxForceData.labName, playerData.forceName, playerData.sandboxForceName)
    else
        log("Impossible Choice for Sandbox: " .. playerData.selectedSandbox)
        return
    end
end

---@param player LuaPlayer
local function StoreCursorBlueprint(player, playerData)
    if playerData.transitionaryBlueprintString == nil then
        playerData.transitionaryBlueprintString = Inventory.GetCursorBlueprintString(player)
    end
end

---@param player LuaPlayer
local function RestoreCursorBlueprint(player, playerData)
    local blueprint = playerData.transitionaryBlueprintString
    if not blueprint then return end

    if player.is_cursor_blueprint() and Inventory.GetCursorBlueprintString(player) == blueprint then
        -- The controller handoff already kept the original blueprint.
        playerData.transitionaryBlueprintString = nil
    elseif Inventory.WasCursorSafelyCleared(player) then
        local status = player.cursor_stack.import_stack(blueprint)
        if status == 0 or status == -1 then player.cursor_stack_temporary = true end
        -- -1 is a partial import: do not discard the original in that case.
        if status == 0 then playerData.transitionaryBlueprintString = nil end
    end
end

local FinishReturn

---@param player LuaPlayer
local function StorePreSandboxStateBeforeEntrance(player, playerData)
    local index = player.index
    if playerData.entryPending or playerData.pendingControllerReturn or playerData.preSandboxInventory
        or restoringInventory[index] then return false end
    -- Put away the physical cursor before taking the inventory. This applies
    -- to an existing God controller too, not just a character about to detach.
    local saved = playerData.transitionaryBlueprintString
    local controller, surface = player.controller_type, player.surface
    restoringInventory[index] = true
    StoreCursorBlueprint(player, playerData)
    if (player.is_cursor_blueprint() and not playerData.transitionaryBlueprintString)
        or (not player.is_cursor_empty() and not player.clear_cursor()) or not player.valid or not player.is_cursor_empty()
        or player.controller_type ~= controller or player.surface ~= surface or not surface.valid then
        restoringInventory[index] = nil
        playerData.transitionaryBlueprintString = saved
        if player.valid then player.print{"messages.sandbox-transition-refused"} end
        return false
    end
    if Inventory.ShouldPersist(controller) then
        local inventory = player.get_main_inventory()
        local held, complete = Inventory.Hold(inventory)
        if not complete then
            Inventory.MoveSnapshot(held, inventory)
            local deferred = Inventory.KeepRemainder(playerData, held)
            restoringInventory[index] = nil
            RestoreCursorBlueprint(player, playerData)
            if deferred then player.print{"messages.sandbox-inventory-overflow"} end
            player.print{"messages.sandbox-transition-refused"}
            return false
        end
        playerData.preSandboxInventory = held
    end
    playerData.preSandboxSurfaceName = surface.name
    playerData.preSandboxPosition = player.position
    playerData.preSandboxController = controller
    playerData.preSandboxCharacter = player.character
    playerData.entryPending = true
    restoringInventory[index] = nil
    return true
end

local function finishEntrance(player, data, surface)
    if not player.valid then return false end
    if data.entryPending and surface.valid and player.surface == surface then
        Sandbox.OnPlayerSurfaceChanged(player)
    end
    if not data.entryPending then return data.insideSandbox ~= nil end
    -- A refused entry never acquired lab permissions. A failed rollback
    -- keeps precisely that distinction when retried with the shortcut.
    if Sandbox.IsPlayerInsideSandbox(player) then
        data.pendingControllerReturn = true
        player.print{"messages.sandbox-return-pending"}
    elseif FinishReturn(player, data) then
        player.print{"messages.sandbox-transition-refused"}
    end
    return false
end

local function enterGod(player, data, surface)
    if not StorePreSandboxStateBeforeEntrance(player, data) then
        Controllers.RestoreRemoteView(player, data)
        return false
    end
    local character = player.character
    if character and character.walking_state.walking then
        character.walking_state = {walking = false, direction = character.walking_state.direction}
    end
    if not Controllers.IsGod(player) then player.set_controller({type = defines.controllers.god}) end
    if not player.valid then return false end
    if character and character.valid and not character.player and not character.associated_player then
        player.associate_character(character)
    end
    if data.entryPending and Controllers.IsGod(player) and surface.valid then
        Teleport.ToPositionOnSurface(player, surface, data.lastSandboxPositions[surface.name] or {0, 0})
    end
    return finishEntrance(player, data, surface)
end

-- Convert the Player to Remote-view, save their previous State, and view Selected Sandbox
---@param player LuaPlayer
function Sandbox.View(player)
    local playerData = storage.players[player.index]
    if Sandbox.IsPlayerInsideSandbox(player) then return end

    local surface = Sandbox.GetOrCreateSandboxSurface(player)
    if surface == nil then
        log("Completely Unknown Sandbox Surface, cannot use")
        return
    end

    -- Store the Player's previous State (that must be referenced to Exit)
    if not StorePreSandboxStateBeforeEntrance(player, playerData) then return end
    Controllers.StoreRemoteView(player, playerData)

    -- Harmlessly begin by Remotely Viewing the Sandbox
    player.set_controller({
        type = defines.controllers.remote,
        surface = surface,
        position = playerData.lastSandboxPositions[surface.name],
    })
    return finishEntrance(player, playerData, surface)
end

-- Convert the Player to God-mode, save their previous State, and enter Selected Sandbox
---@param player LuaPlayer
function Sandbox.Enter(player)
    local playerData = storage.players[player.index]
    if Sandbox.IsPlayerInsideSandbox(player) then return end

    local canBeSafelyReplaced = Controllers.CanBeSafelyReplaced(player)
    if canBeSafelyReplaced ~= true then
        player.create_local_flying_text({
            text = {"", {"messages.sandbox-unsafe-to-replace-controller"}, ": ", canBeSafelyReplaced},
            position = player.position,
        })
        return
    end

    local capturedView = Controllers.StoreRemoteView(player, playerData)
    if not Controllers.SafelyCloseRemoteView(player) then
        if capturedView then Controllers.ClearRemoteView(playerData) end
        player.create_local_flying_text({
            text = {"messages.sandbox-unsafe-to-close-remote-view"},
            position = player.position,
        })
        return
    end

    local surface = Sandbox.GetOrCreateSandboxSurface(player)
    if not surface then
        Controllers.RestoreRemoteView(player, playerData)
        log("Completely Unknown Sandbox Surface, cannot use")
        return
    end
    return enterGod(player, playerData, surface)
end

-- Convert the Player to their previous State, and leave Selected Sandbox
---@param player LuaPlayer
function Sandbox.Exit(player)
    local playerData = storage.players[player.index]

    if not Sandbox.IsPlayerInsideSandbox(player) then
        log("Already outside Sandbox")
        return
    end

    -- Remember where they left off
    playerData.lastSandboxPositions[player.surface.name] = player.position

    local preSandboxSurface = playerData.preSandboxSurfaceName and game.surfaces[playerData.preSandboxSurfaceName]
    if not preSandboxSurface or Sandbox.IsSandbox(preSandboxSurface) then
        local character = playerData.preSandboxCharacter
        if character and character.valid and not Sandbox.IsSandbox(character.surface) then
            preSandboxSurface = character.surface
            playerData.preSandboxPosition = character.position
        else
            preSandboxSurface = game.surfaces["nauvis"]
            if preSandboxSurface and Sandbox.IsSandbox(preSandboxSurface) then preSandboxSurface = nil end
            if not preSandboxSurface then
                for _, surface in pairs(game.surfaces) do
                    if not Sandbox.IsSandbox(surface) then
                        preSandboxSurface = surface
                        break
                    end
                end
            end
            playerData.preSandboxPosition = { 0, 0 }
        end
        if not preSandboxSurface then
            log(player.name .. " has no available Surface to exit the Sandbox")
            player.print{"messages.sandbox-exiting-without-known-entrace"}
            return
        end
        playerData.preSandboxSurfaceName = preSandboxSurface.name
    end

    -- Harmlessly teleport them out of the Sandbox, including a remote-view return.
    local resumeRemote = playerData.preSandboxRemotePosition and playerData.preSandboxRemoteSurfaceName
        and game.surfaces[playerData.preSandboxRemoteSurfaceName]
    local reached = Teleport.ToPositionOnSurface(player, preSandboxSurface, playerData.preSandboxPosition or { 0, 0 })
    if not player.valid or playerData.pendingControllerReturn then return false end
    -- The surface event may already have moved the camera to the saved remote view.
    if not reached and not (resumeRemote and resumeRemote.valid and player.surface == resumeRemote and not playerData.insideSandbox) then
        player.print{"messages.sandbox-transition-refused"}
        return false
    end
    if not resumeRemote then Controllers.SafelyCloseRemoteView(player) end
    return not playerData.insideSandbox and not Sandbox.IsPlayerInsideSandbox(player)
end

-- Keep a Player's God-state, but change between Selected Sandboxes
---@param player LuaPlayer
function Sandbox.Transfer(player)
    local playerData = storage.players[player.index]

    if not Sandbox.IsPlayerInsideSandbox(player) then
        log(player.name .. " was outside Sandbox, so cannot be transferred")
        return
    end

    local surface = Sandbox.GetOrCreateSandboxSurface(player)
    if surface == nil then
        log("Completely Unknown Sandbox Surface, cannot use")
        return
    end

    if not player.valid or not Sandbox.IsPlayerInsideSandbox(player) or playerData.pendingControllerReturn then return false end
    log(player.name .. " transferring Sandboxes: " .. player.surface.name .. " -> " .. surface.name)
    playerData.lastSandboxPositions[player.surface.name] = player.position
    if not Teleport.ToPositionOnSurface(player, surface, playerData.lastSandboxPositions[surface.name] or { 0, 0 }) then
        playerData.selectedSandbox = playerData.insideSandbox or playerData.selectedSandbox
        ToggleGUI.Update(player)
        player.print{"messages.sandbox-transition-refused"}
        return false
    end
    return true
end

-- Change only the player's registered private lab. A shared lab belongs to its force.
function Sandbox.RecordMainForce(player, force, committed)
    local data = storage.players[player.index]
    local sandboxName = Sandbox.NameFromForce(force)
    if not committed and not Lab.RebindPrivate(data.labName, force, sandboxName) then
        data.pendingMainForce = true
        return false
    end
    data.pendingMainForce = nil
    if data.preSandboxForceName or data.insideSandbox then data.preSandboxForceName = force.name end
    data.forceName, data.sandboxForceName = force.name, sandboxName
    return true
end

function Sandbox.OnPlayerForceChanged(player)
    local data = storage.players[player.index]
    local force = player.force
    -- An entry to the sandbox force is not a new owner. Reattaching the old body on
    -- exit may momentarily report its force; the saved return target wins that handoff.
    if not data or restoringInventory[player.index] or Sandbox.IsSandboxForce(force) then return end
    if storage.pendingLabMerges and storage.pendingLabMerges[data.forceName] then return end
    if data.forceName == force.name then data.pendingMainForce = nil; return end
    local moved = Sandbox.RecordMainForce(player, force)
    -- The physical return target follows the actual player, even if the private lab is blocked.
    if not moved and data.insideSandbox then data.preSandboxForceName = force.name end
    if data.insideSandbox and (not moved or Isolation.IsFull() or not Sandbox.GetSandboxChoiceFor(player, player.surface)) then
        player.print{"messages.sandbox-force-changed-while-in-sandbox"}
        Sandbox.Exit(player)
    end
end

-- Determine whether the Player is inside a known Sandbox
---@param player LuaPlayer
---@param surface LuaSurface
function Sandbox.GetSandboxChoiceFor(player, surface)
    local playerData = storage.players[player.index]
    if playerData.pendingMainForce or (storage.pendingLabMerges and storage.pendingLabMerges[playerData.forceName]) then return end
    local lab = storage.labSurfaces[surface.name]
    if lab then
        if lab.retired or lab.forceName ~= playerData.forceName or lab.sandboxForceName ~= playerData.sandboxForceName then return end
        if surface.name == playerData.labName then return Sandbox.player end
        local sandboxForce = storage.sandboxForces[playerData.sandboxForceName]
        if sandboxForce and surface.name == sandboxForce.labName then return Sandbox.force end
        return
    end

    if Factorissimo.IsFactory(surface) then
        local outsideSurface = Factorissimo.GetOutsideSurfaceForFactory(
            surface,
            player.position
        )
        if outsideSurface then
            return Sandbox.GetSandboxChoiceFor(player, outsideSurface)
        end
    end

    return nil
end

---@param player LuaPlayer
local function StorePreSandboxStateOnArrival(player, playerData)
    if playerData.preSandboxForceName == nil then
        if Sandbox.IsSandboxForce(player.force --[[@as LuaForce]]) then
            log(player.name .. " entered a Sandbox as the Sandbox Force; assuming the player force")
            playerData.preSandboxForceName = "player"
        else
            playerData.preSandboxForceName = player.force.name
        end
    end

    if player.permission_group then
        if Permissions.IsSandboxPermissions(player.permission_group.name) then
            log(player.name .. " entered a Sandbox with the Sandbox Permissions; assuming none")
            playerData.preSandboxPermissionGroupId = nil
        else
            playerData.preSandboxPermissionGroupId = player.permission_group.group_id
        end
    else
        playerData.preSandboxPermissionGroupId = nil
    end

    if playerData.preSandboxCheatMode == nil then
        playerData.preSandboxCheatMode = player.cheat_mode
    end

    if playerData.preSandboxSurfaceList == nil then
        playerData.preSandboxSurfaceList = player.game_view_settings.show_surface_list
    end
end

---@param player LuaPlayer
local function EnableSandboxFeatures(player)
    if Isolation.IsFull() then
        -- Swap to the new Force; it has different bonuses!
        local mainForce = Force.GetPlayerMainForce(player)
        local sandboxForce = Force.GetOrCreateSandboxForce(mainForce)
        player.force = sandboxForce


        -- Since the Sandbox might have Cheat Mode enabled, EditorExtensions won't receive an Event for this otherwise
        if player.cheat_mode then player.cheat_mode = false end
        -- Enable Cheat mode _afterwards_, since EditorExtensions will alter the Force (now the Sandbox Force) based on this
        player.cheat_mode = true
    end

    -- Ensure our own Recipes are enabled
    local appropriateForce = Force.GetAppropriateForceForSandbox(player)
    Research.EnableSandboxSpecificResearchIfNecessary(appropriateForce)
end

---@param player LuaPlayer
local function EnforceSandboxPermissions(player)
    if Isolation.IsFull() then
        -- Set some Permissions so the Player cannot affect their other Surfaces
        local newPermissions = Permissions.GetOrCreate(player)
        if newPermissions then
            log("Setting new Player Permissions: " .. player.name .. " -> " .. newPermissions.name)
            player.permission_group = newPermissions
        end

        -- This list allows creating platforms (which is blocked by permissions) and no other surfaces (since this isn't their force)
        player.game_view_settings.show_surface_list = false
    elseif Isolation.IsNone() then
        local visibleNonSandboxSurfaces = 0
        for _, surface in pairs(game.surfaces) do
            if not Sandbox.IsSandbox(surface) and not player.force.get_surface_hidden(surface) then
                visibleNonSandboxSurfaces = visibleNonSandboxSurfaces + 1
            end
        end
        player.game_view_settings.show_surface_list = visibleNonSandboxSurfaces > 1
    end
end

---@param player LuaPlayer
local function RestoreSandboxState(player, playerData)
    if Controllers.IsGod(player) then
        if not playerData.sandboxInventory then
            playerData.sandboxInventory = Inventory.Initialize(player.get_main_inventory())
        end
        local index = player.index
        local previous = restoringInventory[index]
        restoringInventory[index] = true
        playerData.labInventoryInstalled = true
        Inventory.Restore(playerData.sandboxInventory, player.get_main_inventory())
        restoringInventory[index] = previous
    end

    RestoreCursorBlueprint(player, playerData)
end

---@param player LuaPlayer
local function RestorePreSandboxController(player, playerData)
    -- The destination of an exit is not the camera we saved on entry. Only
    -- a physical character can be resumed via SafelyCloseRemoteView.
    local original = playerData.preSandboxController
    if Controllers.IsUsingRemoteView(player) and player.physical_controller_type == defines.controllers.character
        and original and original ~= defines.controllers.character and original ~= defines.controllers.remote then
        if not Controllers.SafelyCloseRemoteView(player) then return false end
    end
    return Controllers.RestoreLastController(player, playerData)
end

local function RestorePreSandboxInventory(player, playerData)
    local backup = playerData.preSandboxInventory
    if not (backup and backup.valid) then
        playerData.preSandboxInventory = nil
        return false
    end

    if player.controller_type == playerData.preSandboxController and Inventory.ShouldPersist(player.controller_type) then
        Inventory.MoveSnapshot(backup, player.get_main_inventory())
    end
    playerData.preSandboxInventory = nil
    return Inventory.KeepRemainder(playerData, backup)
end

function Sandbox.ReturnPendingInventory(player)
    if not (player and player.valid) then return end
    local index = player.index
    local playerData = storage.players[index]
    local pending = playerData and playerData.inventoryReturn
    if not pending or restoringInventory[index] or playerData.insideSandbox or playerData.preSandboxController
            or playerData.pendingControllerReturn or Sandbox.IsSandboxForce(player.force)
            or Sandbox.IsPlayerInsideSandbox(player) or Controllers.IsUsingRemoteView(player)
            or Factorissimo.IsFactoryInsideSandbox(player.surface, player.position) then return end
    local inventory = player.get_main_inventory()
    if not (inventory and inventory.valid) then return end

    restoringInventory[index] = true
    local kept = 0
    for i = 1, #pending do
        local backup = pending[i]
        if backup.valid then
            Inventory.ReturnRemaining(backup, inventory)
            if backup.is_empty() then
                backup.destroy()
            else
                kept = kept + 1
                pending[kept] = backup
            end
        end
    end
    for i = #pending, kept + 1, -1 do pending[i] = nil end
    if kept == 0 then playerData.inventoryReturn = nil end
    restoringInventory[index] = nil
end

---@param player LuaPlayer
local function RestorePreSandboxPermissions(player, playerData)
    -- Don't let anyone attempt to edit Surface Properties of other Surfaces!
    SurfacePropsGUI.Destroy(player)

    -- Swap to their original Force (in case they're not sent back to a Character)
    local name = playerData.preSandboxForceName or playerData.forceName
    local home = (storage.pendingLabMerges and storage.pendingLabMerges[name]) or game.forces[name]
    if home and home.valid and not Sandbox.IsSandboxForce(home) and player.force ~= home then player.force = home end

    -- Toggle Cheat mode _afterwards_, just in case EditorExtensions ever listens to this Event
    local desiredCheatMode = playerData.preSandboxCheatMode or false
    if player.cheat_mode ~= desiredCheatMode then
        player.cheat_mode = desiredCheatMode
    end

    -- Swap to their original Permissions
    local playerPermissions = player.permission_group
    local storedPermissionsId = playerData.preSandboxPermissionGroupId
    if storedPermissionsId then
        if not playerPermissions or playerPermissions.group_id ~= storedPermissionsId then
            log("Restoring Player Permissions: " .. player.name .. " -> " .. storedPermissionsId)
            player.permission_group = game.permissions.get_group(storedPermissionsId)
        end
    else
        if playerPermissions and Permissions.IsSandboxPermissions(playerPermissions.name) then
            log("Removing Player Permissions: " .. player.name)
            player.permission_group = nil
        end
    end

    -- Swap to their original surface-list setting
    local desiredSurfaceList = playerData.preSandboxSurfaceList
    if desiredSurfaceList == nil then desiredSurfaceList = true end
    if player.game_view_settings.show_surface_list ~= desiredSurfaceList then
        player.game_view_settings.show_surface_list = desiredSurfaceList
    end

    if not (home and home.valid and player.force == home) or Sandbox.IsSandboxForce(home) then return false end
    Research.DisableSandboxSpecificResearchIfNecessary(home)
    return true
end

local function CleanStates(playerData)
    playerData.pendingControllerReturn = nil
    playerData.entryPending = nil
    playerData.labInventoryInstalled = nil
    Controllers.ClearRemoteView(playerData)
    -- Cleanup some restored states that may go stale and cannot be relied on later
    playerData.preSandboxForceName = nil
    playerData.preSandboxCheatMode = nil
    playerData.preSandboxSurfaceList = nil
    playerData.preSandboxPermissionGroupId = nil

    -- Cleanup some unused states that may go stale and cannot be relied on later
    playerData.preSandboxCharacter = nil
    playerData.preSandboxController = nil
    playerData.preSandboxPosition = nil
    playerData.preSandboxSurfaceName = nil
end

-- Do not acquire another session over an incomplete return. The player can
-- retry with the ordinary shortcut; no automatic controller switches on tick.
FinishReturn = function(player, data)
    local index = player.index
    if restoringInventory[index] or Sandbox.IsPlayerInsideSandbox(player) then return false end
    restoringInventory[index] = true
    -- Remove the lab contents once, before a controller or permission failure
    -- can let the player collect real items on the destination surface.
    if not data.entryPending and not data.pendingControllerReturn and Controllers.IsGod(player)
        and (data.labInventoryInstalled or (data.labInventoryInstalled == nil and Isolation.IsFull() and data.preSandboxController)) then
        local lab = player.get_main_inventory()
        if lab and lab.valid then
            data.sandboxInventory = Inventory.Persist(lab, data.sandboxInventory)
            lab.clear()
        end
        data.labInventoryInstalled = nil
    end
    local restored = RestorePreSandboxController(player, data)
    if not player.valid then restoringInventory[index] = nil; return false end
    -- Never reset permissions or cheat mode for an entry that did not arrive.
    local home = data.entryPending or RestorePreSandboxPermissions(player, data)
    if not restored or not home or Sandbox.IsPlayerInsideSandbox(player) then
        data.pendingControllerReturn = true
        restoringInventory[index] = nil
        player.print{"messages.sandbox-return-pending"}
        return false
    end
    local deferred = RestorePreSandboxInventory(player, data)
    RestoreCursorBlueprint(player, data)
    Controllers.RestoreRemoteView(player, data)
    CleanStates(data)
    restoringInventory[index] = nil
    Sandbox.ReturnPendingInventory(player)
    if deferred and data.inventoryReturn then player.print{"messages.sandbox-inventory-overflow"} end
    return true
end

-- Is it likely that Swap to God can work?
---@param player LuaPlayer
---@return boolean
function Sandbox.CanEnter(player)
    if Isolation.IsNone() or storage.players[player.index].pendingControllerReturn then return false end
    if player.physical_controller_type ~= defines.controllers.character then return false end
    return Controllers.IsUsingRemoteView(player)
end

-- Convert the Player to God-mode, save their previous State, and enter Selected Sandbox
---@param player LuaPlayer
function Sandbox.SwapToGod(player)
    local playerData = storage.players[player.index]
    if not Sandbox.IsPlayerInsideSandbox(player) then return end

    -- Remember where they left off
    local surface = player.surface
    playerData.lastSandboxPositions[surface.name] = player.position

    -- Get back to their real/physical controllers so we can save them
    local canBeSafelyReplaced = Controllers.CanBeSafelyReplaced(player)
    if canBeSafelyReplaced ~= true then
        player.create_local_flying_text({
            text = {"", {"messages.sandbox-unsafe-to-replace-controller"}, ": ", canBeSafelyReplaced},
            position = player.position,
        })
        return
    end
    local previousBlueprint = playerData.transitionaryBlueprintString
    StoreCursorBlueprint(player, playerData)
    if not Controllers.SafelyCloseRemoteView(player) then
        playerData.transitionaryBlueprintString = previousBlueprint
        player.create_local_flying_text({
            text = {"messages.sandbox-unsafe-to-close-remote-view"},
            position = player.position,
        })
        return
    end

    if playerData.pendingControllerReturn or not surface.valid or not enterGod(player, playerData, surface) then return end
    -- A surface change normally installs the lab state. Only a controller-only
    -- transition on the same surface needs an explicit restore.
    if player.surface == surface and not playerData.insideSandbox then Sandbox.OnPlayerSurfaceChanged(player) end
end

-- Update whether the Player is inside a known Sandbox
---@param player LuaPlayer
function Sandbox.OnPlayerSurfaceChanged(player, previousSurfaceIndex)
    local index = player.index
    if restoringInventory[index] then return end
    local playerData = storage.players[index]
    if not playerData or playerData.pendingControllerReturn then return end
    local insideSandbox = Sandbox.GetSandboxChoiceFor(player, player.surface)
    local lastKnownSandbox = playerData.insideSandbox

    local wasInSandbox = lastKnownSandbox ~= nil
    local nowInSandbox = not not insideSandbox

    if not wasInSandbox and nowInSandbox and not Controllers.IsSandboxSupported(player) then
        log(player.name .. " entered a Sandbox with the Controller ID " .. player.controller_type .. "; bailing out.")
        player.create_local_flying_text({
            text = {"messages.sandbox-entrace-from-unsupported-controller"},
            position = player.position,
        })
        return -- external arrival: do not acquire a session or restore one on departure
    end
    if not wasInSandbox and nowInSandbox and Controllers.IsGod(player)
            and not playerData.entryPending and not playerData.preSandboxController then
        -- An external teleport bypassed enterGod. Hold real stacks before
        -- installing the lab template, just as on a shortcut entry. The event
        -- gives us the previous surface but not a position on that surface.
        if not StorePreSandboxStateBeforeEntrance(player, playerData) then return end
        local origin = previousSurfaceIndex and game.surfaces[previousSurfaceIndex]
        if origin and origin.valid and not Sandbox.IsSandbox(origin) then
            playerData.preSandboxSurfaceName = origin.name
            playerData.preSandboxPosition = {0, 0}
        end
    end
    playerData.insideSandbox = insideSandbox

    if not wasInSandbox and nowInSandbox then
        log(player.name .." entered a Sandbox: " .. player.surface.name)

        -- nil is reserved for old sessions which predate the installation
        -- marker. Leaving during setup must not clear an uninstalled inventory.
        playerData.labInventoryInstalled = false
        playerData.entryPending = nil
        StorePreSandboxStateOnArrival(player, playerData)
        local surface = player.surface
        local function stillHere()
            return player.valid and surface.valid and player.surface == surface and playerData.insideSandbox == insideSandbox
                and not playerData.pendingControllerReturn
        end
        EnableSandboxFeatures(player)
        if not stillHere() then return end
        EnforceSandboxPermissions(player)
        if not stillHere() then return end
        RestoreSandboxState(player, playerData)
        if stillHere() then player.force.chart_all(surface) end

    elseif wasInSandbox and not nowInSandbox then
        log(player.name .. " exiting last known Sandbox " .. lastKnownSandbox .. " to new Surface: " .. player.surface.name)

        if Isolation.IsNone() and not Sandbox.IsSandboxForce(player.force) then
            playerData.preSandboxForceName = player.force.name
        end
        StoreCursorBlueprint(player, playerData)
        FinishReturn(player, playerData)

    elseif wasInSandbox and nowInSandbox then
        log(player.name .. " transferred from last known Sandbox " .. lastKnownSandbox .. " to new Surface: " .. player.surface.name)

        player.force.chart_all(player.surface)
    elseif not nowInSandbox then
        Sandbox.ReturnPendingInventory(player)
    end
end

-- Enter, Exit, or Transfer a Player across Sandboxes
function Sandbox.Toggle(player_index)
    local player = game.players[player_index]
    local playerData = storage.players[player.index]
    if restoringInventory[player_index] or (playerData.entryPending and not playerData.pendingControllerReturn) then return end

    if Factorissimo.IsFactoryInsideSandbox(player.surface, player.position) then
        player.create_local_flying_text({
            text = {"messages.factorissimo-cannot-change-sandbox"},
            position = player.position,
        })
        return
    end

    if playerData.pendingControllerReturn then
        if Sandbox.IsPlayerInsideSandbox(player) then Sandbox.Exit(player) end
        if player.valid and playerData.pendingControllerReturn and not Sandbox.IsPlayerInsideSandbox(player) then
            FinishReturn(player, playerData)
        end
        return
    end

    if not Sandbox.IsEnabled(playerData.selectedSandbox) then
        playerData.selectedSandbox = Sandbox.player
    end

    if Sandbox.IsPlayerInsideSandbox(player)
            and playerData.insideSandbox ~= playerData.selectedSandbox
    then
        Sandbox.Transfer(player)
    elseif Sandbox.IsPlayerInsideSandbox(player) then
        Sandbox.Exit(player)
    else
        -- Choosing the entrance method must follow, not precede, a delayed
        -- change of isolation. Otherwise a remote visit can become a God visit.
        if storage.effectiveIsolation then
            if not Force.RetryLabMerges() or not Isolation.OnLevelChanged() then return end
        end
        if Isolation.IsFull() then
            Sandbox.Enter(player)
        elseif Isolation.IsNone() then
            Sandbox.View(player)
        end
    end
end

return Sandbox
