-- Managing multiple overlapping Controllers for each Player
local Controllers = {}

-- Determine if the Character is being used
---@param player LuaPlayer
---@return boolean
function Controllers.IsCharacter(player)
    return player.controller_type == defines.controllers.character
end

-- Determine if the God is being used
---@param player LuaPlayer
---@return boolean
function Controllers.IsGod(player)
    return player.controller_type == defines.controllers.god
end

-- Determine if the Remote View is being used
---@param player LuaPlayer
---@return boolean
function Controllers.IsUsingRemoteView(player)
    return player.controller_type == defines.controllers.remote
end

-- Determine if the Editor is being used
---@param player LuaPlayer
---@return boolean
function Controllers.IsUsingEditor(player)
    return player.controller_type == defines.controllers.editor
end

-- Determine if the Character is riding a Rocket from/to a Platform
---@param player LuaPlayer
---@return boolean
function Controllers.IsRidingRocket(player)
    return player.driving and player.character ~= nil and player.vehicle == nil
end

-- Determine if the Player's Controller is valid for use as-is with the Sandbox
---@param player LuaPlayer
---@return boolean
function Controllers.IsSandboxCompatible(player)
    return player.controller_type == defines.controllers.god
end

-- Determine if the Player's Controller is valid for use within the Sandbox
---@param player LuaPlayer
---@return boolean
function Controllers.IsSandboxSupported(player)
    return player.controller_type == defines.controllers.god
        or player.controller_type == defines.controllers.remote
        or player.controller_type == defines.controllers.editor
end

---@param player LuaPlayer
---@param reason string
---@return LocalisedString
local function LogUnstablePlayer(player, reason)
    log("Player " .. player.name .. " is not stable because: " .. reason)
    return {"messages.sandbox-unsafe-to-replace-controller-" .. reason}
end

-- Determine if the current state is stable enough to revert back to later on
---@param player LuaPlayer
---@param skipRetry true | nil
---@return true | LocalisedString stable
function Controllers.CanBeSafelyReplaced(player, skipRetry)
    if player.controller_type == defines.controllers.cutscene then
        return LogUnstablePlayer(player, "watching-a-cutscene")
    end

    -- Jetpacks are a different, temporary type of character, and we're not fully integrated with those types of mods
    if player.character and player.character.name == "character-jetpack" then
        return LogUnstablePlayer(player, "using-a-jetpack")
    end

    -- Using the Editor, so the real state isn't accessible
    if Controllers.IsUsingEditor(player) then
        player.toggle_map_editor()
        if skipRetry then
            return LogUnstablePlayer(player, "using-the-editor")
        else
            return Controllers.CanBeSafelyReplaced(player, true)
        end
    end

    -- Has an important stashed controller that might be lost (like in the remote view, but while an editor)
    if player.stashed_controller_type and player.stashed_controller_type ~= defines.controllers.editor then
        return LogUnstablePlayer(player, "controller-stashed")
    end

    -- Some funny business will occur soon: transferring surfaces, controller swapping, etc
    if Controllers.IsRidingRocket(player) then
        return LogUnstablePlayer(player, "riding-a-rocket")
    end

    -- Some Remote Views are more stable than others
    if Controllers.IsUsingRemoteView(player) then
        -- Swapping back to non-Characters will "purge" or "initialize" their inventories
        if player.physical_controller_type ~= nil
            and player.physical_controller_type ~= defines.controllers.character
        then
            return LogUnstablePlayer(player, "remote-view-while-not-physical")
        end

        -- The character might be recreated/teleported soon, but swapping back to it does not "insert" them into the platform anyway
        if player.physical_surface.platform ~= nil then
            return LogUnstablePlayer(player, "riding-a-platform")
        end

        -- Swapping back to this character will place them on the surface, not in the vehicle
        if player.driving or (player.character and player.character.driving) then
            return LogUnstablePlayer(player, "remote-view-while-driving")
        end
    end

    -- Moving vehicles would continue moving
    if player.driving and player.vehicle and player.vehicle.speed ~= 0 then
        return LogUnstablePlayer(player, "in-moving-vehicle")
    end

    return true
end

-- Store the last known Remote View state for potentially returning later
---@param player LuaPlayer
---@return boolean stored
function Controllers.StoreRemoteView(player, playerData)
    if not Controllers.IsUsingRemoteView(player) then
        return false
    end
    if Sandbox.IsSandbox(player.surface) then
        return false
    end
    playerData.preSandboxRemoteSurfaceName = player.surface.name
    playerData.preSandboxRemotePosition = player.position
    playerData.preSandboxRemoteCenteredOn = player.centered_on
    return true
end

function Controllers.ClearRemoteView(playerData)
    playerData.preSandboxRemotePosition = nil
    playerData.preSandboxRemoteSurfaceName = nil
    playerData.preSandboxRemoteCenteredOn = nil
end

-- Consume the saved view only once the player has reached it.
---@param player LuaPlayer
---@return boolean restored
function Controllers.RestoreRemoteView(player, playerData)
    if not playerData.preSandboxRemotePosition
        or not playerData.preSandboxRemoteSurfaceName
        or not game.surfaces[playerData.preSandboxRemoteSurfaceName]
    then
        return false
    end
    local preSandboxRemotePosition = playerData.preSandboxRemotePosition
    local preSandboxRemoteSurfaceName = playerData.preSandboxRemoteSurfaceName
    local preSandboxRemoteCenteredOn = playerData.preSandboxRemoteCenteredOn
    local target = game.surfaces[preSandboxRemoteSurfaceName]
    player.set_controller({
        type = defines.controllers.remote,
        surface = target,
        position = preSandboxRemotePosition,
    })
    if not player.valid or not target.valid or not Controllers.IsUsingRemoteView(player) or player.surface ~= target then
        return false
    end
    if preSandboxRemoteCenteredOn and preSandboxRemoteCenteredOn.valid then
        player.centered_on = preSandboxRemoteCenteredOn
    end
    Controllers.ClearRemoteView(playerData)
    return true
end

-- If using Remote View, attempt to go back to the Character
---@param player LuaPlayer
---@return boolean success
function Controllers.SafelyCloseRemoteView(player)
    if not Controllers.IsUsingRemoteView(player) then
        return true
    end
    if player.physical_controller_type == defines.controllers.character then
        local character = player.character
        -- Cannot close a Remote View without a real Character
        if not character then return false end
        -- Being on a Platform means the Remote View must remain open
        if character.surface.platform then return false end
        -- Somehow swapping to the Character while driving exits the vehicle
        if character.driving then return false end

        if character.surface_index ~= player.surface_index then
            if not Teleport.ToPositionOnSurface(player, character.surface, character.position) then return false end
            if not player.valid or not character.valid or player.character ~= character
                or player.surface ~= character.surface or character.driving or character.surface.platform
                or (character.player and character.player ~= player)
                or (character.associated_player and character.associated_player ~= player) then return false end
            if not Controllers.IsUsingRemoteView(player) then return Controllers.IsCharacter(player) end
            if player.physical_controller_type ~= defines.controllers.character then return false end
        end
        player.set_controller({
            type = defines.controllers.character,
            character = character,
        })
        return player.valid and Controllers.IsCharacter(player) and player.character == character
    else
        return false
    end
end

---@param player LuaPlayer
---@param character LuaEntity
local function AttachPlayerToCharacter(player, character)
    if character.player and character.player ~= player then return false end
    if character.associated_player and character.associated_player ~= player then return false end
    local controller, body = player.controller_type, player.character
    if Sandbox.IsSandbox(character.surface) or not player.teleport(character.position, character.surface) then return false end
    if not player.valid or not character.valid or character.surface ~= player.surface or Sandbox.IsSandbox(player.surface)
        or (character.player and character.player ~= player)
        or (character.associated_player and character.associated_player ~= player) then return false end
    if Controllers.IsCharacter(player) then return player.character == character end
    if player.controller_type ~= controller or player.character ~= body then return false end
    player.set_controller({type = defines.controllers.character, character = character})
    return player.valid and character.valid and Controllers.IsCharacter(player) and player.character == character
end

-- Ensure the Player has a Character (or similar) to go back to
---@param player LuaPlayer
---@return boolean restored
function Controllers.RestoreLastController(player, playerData)
    local original = playerData.preSandboxController
    -- Never put a saved God/editor inventory on a body supplied by a different controller.
    if Controllers.IsCharacter(player) then return not Inventory.ShouldPersist(original) end
    if Controllers.IsUsingRemoteView(player) and (original == defines.controllers.remote
        or (player.physical_controller_type == defines.controllers.character and not Inventory.ShouldPersist(original))) then
        return true
    end
    if Inventory.ShouldPersist(original) then
        if player.controller_type == original then return true end
        if original == defines.controllers.editor and not player.admin then return false end
        local surface = playerData.preSandboxSurfaceName and game.surfaces[playerData.preSandboxSurfaceName]
        if not surface or Sandbox.IsSandbox(surface) or not playerData.preSandboxPosition
            or not player.teleport(playerData.preSandboxPosition, surface) then return false end
        if not player.valid or not surface.valid or player.surface ~= surface then return false end
        player.set_controller({type = original})
        return player.valid and player.controller_type == original
    end

    if Controllers.IsUsingEditor(player) then
        -- The Editor might be how they came in
        if playerData.preSandboxController == nil then return true end
        -- The Editor needs another layer of exiting otherwise
        player.toggle_map_editor()
        -- Then it's possible there's nothing to do
        if player.controller_type == defines.controllers.character then return true end
    end

    -- Hopeful situation: we directly know about the last valid character
    if playerData.preSandboxController == defines.controllers.character
        and playerData.preSandboxCharacter
        and playerData.preSandboxCharacter.valid
    then
        -- A refused teleport or a temporary owner is not a lost body. Keep
        -- this target for the next attempt instead of spawning a substitute.
        return AttachPlayerToCharacter(player, playerData.preSandboxCharacter)
    end

    -- Still hopeful situation: the player was associated to the character somehow
    local characters = player.get_associated_characters()
    if #characters > 0 then
        if #characters > 1 then
            player.print{"messages.choose-first-associated-character"}
        end
        local controller, body = player.controller_type, player.character
        for _, character in ipairs(characters) do
            if character.valid and not character.player and AttachPlayerToCharacter(player, character) then return true end
            if not player.valid or player.controller_type ~= controller or player.character ~= body then return false end
        end
        if original == defines.controllers.character then return false end
    end

    -- Still hopeful situation: we know about the last non-character controller and location
    if playerData.preSandboxController
        and playerData.preSandboxController ~= defines.controllers.character
        and playerData.preSandboxPosition
        and playerData.preSandboxSurfaceName
    then
        local surface = game.surfaces[playerData.preSandboxSurfaceName]
        if not surface or not player.teleport(playerData.preSandboxPosition, surface) then return false end
        if original == defines.controllers.remote then return false end
        player.set_controller({ type = original })
        return player.valid and player.controller_type == original
    end

    local surface = playerData.preSandboxSurfaceName and game.surfaces[playerData.preSandboxSurfaceName] or game.surfaces["nauvis"]
    local position = playerData.preSandboxPosition or { 0, 0 }

    -- Proximity is not ownership: an unoccupied character here may belong to another player.
    if not surface or Sandbox.IsSandbox(surface) or not player.teleport(position, surface) then return false end
    if not player.valid or not surface.valid or player.surface ~= surface then return false end
    local name = playerData.preSandboxForceName or playerData.forceName
    local home = (storage.pendingLabMerges and storage.pendingLabMerges[name]) or game.forces[name]
    if not (home and home.valid) or Sandbox.IsSandboxForce(home) then return false end
    local recreated = surface.create_entity {
        name = "character", position = position, force = home,
        raise_built = true, move_stuck_players = true,
    }
    if not (recreated and recreated.valid) then return false end
    playerData.preSandboxCharacter = recreated
    playerData.preSandboxController = defines.controllers.character
    if not player.valid or recreated.force ~= home or recreated.surface ~= surface
        or (recreated.player and recreated.player ~= player)
        or (recreated.associated_player and recreated.associated_player ~= player) then return false end
    if not recreated.player and not recreated.associated_player then player.associate_character(recreated) end
    player.print{"messages.character-lost"}
    return AttachPlayerToCharacter(player, recreated)
end

return Controllers
