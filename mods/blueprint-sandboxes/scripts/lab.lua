-- Manage the Lab-like Surfaces
local Lab = {}

Lab.pfx = BPSB.pfx .. "lab-"
local pfxLength = string.len(Lab.pfx)

Lab.equipmentString = "0eNqFkdFqhDAQRf9lnuOi2WbB/EopQd3RDsRRkrjUSv69iQtSikvzNrlzz51MNmjtgrMjDqA3oG5iD/p9A08DNzbfcTMiaECLXXDUFcjohrVIDnR90yFEAcR3/AJdRXHibGkoDvc82d8OGT8EIAcKhM/gvVgNL2OLLiHFa4yAefLJOXFOS7RSwAq6kDHP8Qckxf8veQEs07zt0vfojKfvhKjK45wkXY8k4p44SUX3iT6c4C9qD5AXta/k2W08hkA8+NzlcJweaJak2TQm3g0FHJMU3IIxby/XeT3HPwp4oPN7irrJ+q2ulZLqdpVVjD/mj6gB"

-- A unique per-Player Lab Name
---@param player LuaPlayer
function Lab.NameFromPlayer(player)
    return Lab.pfx .. "p-" .. player.name
end

-- A unique per-Force Lab Name
---@param force LuaForce
function Lab.NameFromForce(force)
    return Lab.pfx .. "f-" .. force.name
end

-- Whether the Surface (or Force) is specific to a Lab
function Lab.IsLab(thingWithName)
    return string.sub(thingWithName.name, 1, pfxLength) == Lab.pfx
end

-- A human-readable Lab Name
---@param labName string
---@return LocalisedString
function Lab.LocalisedNameFromLabName(labName)
    local identifier = string.sub(labName, pfxLength + 3)

    local type = string.sub(labName, pfxLength + 1, pfxLength + 1)
    if type == "p" then type = "[img=" .. BPSB.pfx .. "player]"
    elseif type == "f" then type = "[img=" .. BPSB.pfx .. "force]"
    else type = "" end

    return {
        "",
        "[img=shortcut." .. ToggleGUI.toggleShortcut .. "]",
        " ",
        identifier,
        type,
    }
end

-- Create a new Lab Surface, if necessary
---@param labName string
---@param forceName string
---@param sandboxForceName string
function Lab.GetOrCreateSurface(labName, forceName, sandboxForceName)
    local surface = game.surfaces[labName]

    if not Lab.IsLab({ name = labName }) then
        log("Not a Lab, won't Create: " .. labName)
        return
    end

    if surface then
        if storage.labSurfaces[labName] then
            if storage.labSurfaces[labName].retired then return end
            return surface
        end
        log("Found a Lab Surface, but not the Data; recreating it for safety")
    end

    log("Creating Lab: " .. labName)
    storage.labSurfaces[labName] = {
        forceName = forceName,
        sandboxForceName = sandboxForceName,
        equipmentBlueprints = Equipment.Init(Lab.equipmentString),
    }
    if not surface then
        surface = game.create_surface(labName, {
            default_enable_all_autoplace_controls = false,
            cliff_settings = { cliff_elevation_0 = 1024 },
        })
    end

    return surface
end

function Lab.RebindPrivate(name, main, sandboxName)
    local surface, data = game.surfaces[name], storage.labSurfaces[name]
    if not (surface and Lab.IsLab(surface) and data) or data.retired then return end
    if data.forceName == main.name and data.sandboxForceName == sandboxName then return end
    for _, shared in pairs(storage.sandboxForces) do if shared.labName == name then return end end
    local oldMain = game.forces[data.forceName]
    local oldSandbox = game.forces[data.sandboxForceName]
    local target = Isolation.IsFull() and Force.GetOrCreateSandboxForce(main) or main
    data.forceName, data.sandboxForceName = main.name, sandboxName
    local function transfer(old)
        if not old or old == target then return end
        for _, entity in pairs(surface.find_entities_filtered{force=old}) do
            if entity.valid and entity.type ~= "character" then entity.force = target end
        end
    end
    transfer(oldMain); transfer(oldSandbox)
    -- A real force merge may already have moved the old main-force entities.
    if not oldMain then transfer(main) end
    RemoteView.DetermineVisibilityForEveryone(surface)
end

-- Never delete a shared lab underneath a viewer/physical body. A refusal keeps its
-- exact surface and inventory registered for later cleanup, not for the next force of the same name.
function Lab.TryRetired()
    local pending = storage.retiredLabDeletes
    if not pending then return end
    for index, record in pairs(pending) do
        local surface = record.surface
        if not surface.valid or storage.labSurfaces[surface.name] ~= record.data then
            pending[index] = nil
        else
            local busy = false
            for _, p in pairs(game.players) do
                if p.surface == surface or p.physical_surface == surface then busy = true; break end
            end
            if not busy and Lab.DeleteLab(surface.name) then pending[index] = nil end
        end
    end
    if not next(pending) then storage.retiredLabDeletes = nil end
end

function Lab.RetireMerged(name, oldMain, oldSandbox)
    local surface, data = game.surfaces[name], storage.labSurfaces[name]
    if not (surface and data and data.forceName == oldMain and data.sandboxForceName == oldSandbox) then return end
    data.retired, data.forceName, data.sandboxForceName = true, nil, nil
    storage.retiredLabDeletes = storage.retiredLabDeletes or {}
    storage.retiredLabDeletes[surface.index] = {surface=surface, data=data}
    Lab.TryRetired()
end

-- The pre-deletion event owns disposal: delete_surface may refuse or defer the request.
function Lab.DeleteLab(surfaceName)
    local surface = game.surfaces[surfaceName]
    if not surface or not storage.labSurfaces[surfaceName] then return false end
    log("Deleting Lab: " .. surfaceName)
    return game.delete_surface(surface)
end

function Lab.ReleaseLab(surfaceName)
    local data = storage.labSurfaces[surfaceName]
    if not data then return end
    storage.labSurfaces[surfaceName] = nil
    local inventory = data.equipmentBlueprints
    if inventory and inventory.valid then inventory.destroy() end
end

function Lab.GetEquipmentInventory(surface)
    if not surface or not surface.valid or not Lab.IsLab(surface) or game.surfaces[surface.name] ~= surface then return end
    local data = storage.labSurfaces[surface.name]
    local inventory = data and not data.retired and data.equipmentBlueprints
    if inventory and inventory.valid and #inventory > 0 then
        local blueprint = inventory[1]
        if blueprint.valid_for_read and blueprint.is_blueprint then return inventory, data end
    end
end

-- Unlike prefix-based recognition for travel, these mutations require the exact registered lab.
function Lab.GetActorRole(player, surface)
    if not player or not player.valid then return end
    local equipment, data = Lab.GetEquipmentInventory(surface)
    if not equipment then return end
    local forceLab = storage.sandboxForces[data.sandboxForceName]
    if forceLab and forceLab.labName == surface.name and forceLab.forceName == data.forceName then
        local mainForce = game.forces[data.forceName]
        if mainForce and mainForce.valid
                and (player.force == mainForce or player.force == game.forces[data.sandboxForceName]) then
            return Sandbox.force
        end
        return
    end
    local actor = storage.players[player.index]
    if actor and actor.labName == surface.name then return Sandbox.player end
end

function Lab.CanReset(player, surface)
    local role = Lab.GetActorRole(player, surface)
    if not role then return false, "lab-only" end
    if role == Sandbox.force and settings.global[Settings.onlyAdminsForceReset].value
            and game.is_multiplayer() and not player.admin then
        return false, "only-admins"
    end
    return true
end

-- Set the Lab's equipment Blueprint for a Surface
---@param surface LuaSurface
---@return string
function Lab.GetEquipmentBlueprint(surface)
    local inventory = Lab.GetEquipmentInventory(surface)
    if inventory then
        ---@type LuaItemStack
        local blueprint = inventory[1]
        return blueprint.export_stack()
    else
        return Lab.equipmentString
    end
end

-- Set the Lab's equipment Blueprint for a Surface
---@param surface LuaSurface
function Lab.SetEquipmentBlueprint(surface, equipmentString)
    local inventory = Lab.GetEquipmentInventory(surface)
    if not inventory then return false end
    log("Setting Lab equipment: " .. surface.name)
    return Equipment.Set(inventory, equipmentString)
end

-- Reset the Lab a Player is currently in
---@param player LuaPlayer
function Lab.Reset(player)
    local surface = player.surface
    if not Lab.CanReset(player, surface) then return false end
    log("Resetting Lab: " .. surface.name)
    Teleport.ToCenterOfSurface(player)
    if player.surface ~= surface or not Lab.CanReset(player, surface) then return false end
    surface.clear(false)
    return true
end

-- Remote calls to exclude a Lab from mods that manually generate features
---@param surface LuaSurface
function Lab.ExcludeFromMods(surface)
    log("Excluding surface from other mods: " .. surface.name)

    if remote.interfaces["RSO"] then
        pcall(remote.call, "RSO", "ignoreSurface", surface.name)
    end

    if remote.interfaces["dangOreus"] then
        pcall(remote.call, "dangOreus", "toggle", surface.name)
    end

    if remote.interfaces["AbandonedRuins"] then
        pcall(remote.call, "AbandonedRuins", "exclude_surface", surface.name)
    end
end

-- Set some important Surface settings for a Lab
---@param surface LuaSurface
function Lab.AfterCreate(surface)
    if not Lab.IsLab(surface) then
        log("Not a Lab, won't handle Creation: " .. surface.name)
        return false
    end

    log("Handling Creation of Lab: " .. surface.name)

    Lab.ExcludeFromMods(surface)

    surface.freeze_daytime = true
    surface.daytime = 0.95
    surface.show_clouds = false
    surface.generate_with_lab_tiles = true
    surface.ignore_surface_conditions = true
    surface.localised_name = Lab.LocalisedNameFromLabName(surface.name)

    return true
end

-- Add some helpful initial Entities to a Lab
---@param surface LuaSurface
function Lab.Equip(surface)
    local inventory, surfaceData = Lab.GetEquipmentInventory(surface)
    if not inventory then return false end
    local force = game.forces[surfaceData.forceName]
    if not force or not force.valid then return false end
    if Isolation.IsFull() then
        if not storage.forces[force.name] then return false end
        force = Force.GetOrCreateSandboxForce(force)
    end
    Equipment.Place(inventory[1], surface, force.name)

    return true
end

-- Update all Entities in Lab with a new Force
---@param surface LuaSurface
---@param force LuaForce
function Lab.AssignEntitiesToForce(surface, force)
    if not Lab.IsLab(surface) then
        log("Not a Lab, won't Reassign: " .. surface.name)
        return false
    end

    log("Reassigning Lab to: " .. surface.name .. " -> " .. force.name)

    for _, entity in pairs(surface.find_entities_filtered {
        force = force,
        invert = true,
    }) do
        if entity.valid then entity.force = force end
    end

    return true
end

return Lab
