-- Manage the Lab-like Surfaces
local Lab = {}

Lab.pfx = BPSB.pfx .. "lab-"
local pfxLength = string.len(Lab.pfx)

Lab.equipmentString = "0eNqFkdFqhDAQRf9lnuOi2WbB/EopQd3RDsRRkrjUSv69iQtSikvzNrlzz51MNmjtgrMjDqA3oG5iD/p9A08DNzbfcTMiaECLXXDUFcjohrVIDnR90yFEAcR3/AJdRXHibGkoDvc82d8OGT8EIAcKhM/gvVgNL2OLLiHFa4yAefLJOXFOS7RSwAq6kDHP8Qckxf8veQEs07zt0vfojKfvhKjK45wkXY8k4p44SUX3iT6c4C9qD5AXta/k2W08hkA8+NzlcJweaJak2TQm3g0FHJMU3IIxby/XeT3HPwp4oPN7irrJ+q2ulZLqdpVVjD/mj6gB"

-- An external rename can occupy the canonical name of a different owner who
-- hasn't opened their lab yet. Allocate a distinct name, never share the lab.
local function availableName(base)
    local data = storage.labSurfaces and storage.labSurfaces[base]
    if not (data and (data.renamed or data.retired)) then return base end
    local reserved = {}
    for _, owner in pairs(storage.players) do reserved[owner.labName] = true end
    for _, owner in pairs(storage.sandboxForces) do reserved[owner.labName] = true end
    local name, suffix = base, 1
    repeat
        suffix = suffix + 1
        name = base .. "-" .. suffix
    until not game.surfaces[name] and not reserved[name]
    return name
end

-- A unique per-Player Lab Name
---@param player LuaPlayer
function Lab.NameFromPlayer(player)
    return availableName(Lab.pfx .. "p-" .. player.name)
end

-- A unique per-Force Lab Name
---@param force LuaForce
function Lab.NameFromForce(force)
    return availableName(Lab.pfx .. "f-" .. force.name)
end

-- Whether the Surface (or Force) is specific to a Lab
function Lab.IsLab(thingWithName)
    local name = thingWithName.name
    return string.sub(name, 1, pfxLength) == Lab.pfx or (storage.labSurfaces and storage.labSurfaces[name] ~= nil)
end

function Lab.Rename(oldName, surface)
    local data, name = storage.labSurfaces[oldName], surface.name
    if not data or name == oldName then return end
    storage.labSurfaces[oldName], storage.labSurfaces[name] = nil, data
    data.renamed = true
    local function retarget(owner)
        if owner.labName == oldName then owner.labName = name
        elseif owner.labName == name then owner.labName = availableName(name) end
    end
    for _, owner in pairs(storage.sandboxForces) do retarget(owner) end
    for _, owner in pairs(storage.players) do
        retarget(owner)
        local positions = owner.lastSandboxPositions
        if positions then positions[name], positions[oldName] = positions[oldName], nil end
    end
    RemoteView.DetermineVisibilityForEveryone(surface)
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
            local data = storage.labSurfaces[labName]
            if data.retired or data.forceName ~= forceName or data.sandboxForceName ~= sandboxForceName then return end
            return surface
        end
        log("Refusing an existing lab without ownership data: " .. labName)
        return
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

-- Keep lab metadata local; only the exact old owners can supply entities for a plan.
function Lab.PlanTransfer(plans, surface, target, main, sandboxName)
    local data = storage.labSurfaces[surface.name]
    if not (data and not data.retired and Lab.IsLab(surface) and target and target.valid) then return false end
    -- The player's current force need not be the one that inherited the lab entities.
    local inherited = storage.pendingLabMerges and storage.pendingLabMerges[data.forceName]
    local oldMain = game.forces[data.forceName]
    if inherited and oldMain then return false end -- merge unfinished or source name reused
    oldMain = oldMain or inherited
    local oldSandbox = game.forces[data.sandboxForceName]
    if not (oldMain and oldMain.valid) then return false end
    local owners = {[oldMain.index] = true}
    if oldSandbox then owners[oldSandbox.index] = true end
    plans[#plans + 1] = {surface = surface, owners = owners, destination = target,
        mainName = main and main.name, sandboxName = sandboxName}
    return true
end

function Lab.CommitTransfers(plans)
    if not plans[1] then return true end
    -- Keep private ownership records out of the remote payload. A synchronous
    -- factory transfer may rename, retire or remove a lab before returning.
    local owners, seen = {}, {}
    for i, plan in ipairs(plans) do
        local surface = plan.surface
        if not (surface.valid and plan.destination.valid) or seen[surface.index] then return false end
        local data = storage.labSurfaces[surface.name]
        if not data or data.retired then return false end
        seen[surface.index] = true
        owners[i] = {data = data, main = data.forceName, sandbox = data.sandboxForceName, epoch = data.orderEpoch}
    end
    local function current(i, plan)
        local owner, surface = owners[i], plan.surface
        return surface.valid and plan.destination.valid and storage.labSurfaces[surface.name] == owner.data
            and not owner.data.retired and owner.data.orderEpoch == owner.epoch
            and owner.data.forceName == owner.main and owner.data.sandboxForceName == owner.sandbox
    end
    local interface = remote.interfaces[Factorissimo.name]
    if interface then
        -- A legacy single-lab API cannot safely commit a multi-lab transition.
        if not interface.rebind_sandbox_labs or not remote.call(Factorissimo.name, "rebind_sandbox_labs", plans) then
            log("Blueprint Sandboxes: refusing inconsistent or unsupported factory transfer")
            return false
        end
    else
        for i, plan in ipairs(plans) do
            if not current(i, plan) then return false end
            for _, entity in pairs(plan.surface.find_entities_filtered {}) do
                if entity.valid and entity.type ~= "character" and entity.type ~= "linked-container"
                    and plan.owners[entity.force_index] and entity.force ~= plan.destination then entity.force = plan.destination end
            end
        end
    end
    for i, plan in ipairs(plans) do if not current(i, plan) then return false end end
    for i, plan in ipairs(plans) do
        if plan.mainName then
            local data = owners[i].data
            if data.forceName ~= plan.mainName or data.sandboxForceName ~= plan.sandboxName then
                data.orderEpoch = (data.orderEpoch or 0) + 1
            end
            data.forceName, data.sandboxForceName = plan.mainName, plan.sandboxName
        end
    end
    for _, plan in ipairs(plans) do
        if plan.mainName and plan.surface.valid then RemoteView.DetermineVisibilityForEveryone(plan.surface) end
    end
    return true
end

function Lab.RebindPrivate(name, main, sandboxName, batch)
    local surface, data = game.surfaces[name], storage.labSurfaces[name]
    if not surface and not data then return true end -- no private lab yet
    if not (surface and Lab.IsLab(surface) and data) or data.retired then return false end
    for _, shared in pairs(storage.sandboxForces) do if shared.labName == name then return false end end
    if data.forceName == main.name and data.sandboxForceName == sandboxName then return true end
    local target = Isolation.IsFull() and Force.GetOrCreateSandboxForce(main) or main
    local plans = batch or {}
    if not Lab.PlanTransfer(plans, surface, target, main, sandboxName) then return false end
    return batch ~= nil or Lab.CommitTransfers(plans)
end

local function prepareRemoval(surface)
    local interface = remote.interfaces[Factorissimo.name]
    return not interface or (interface.prepare_sandbox_removal and remote.call(Factorissimo.name, "prepare_sandbox_removal", surface))
end

-- Never delete a retired lab underneath a viewer/physical body. A refusal keeps its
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
            if not busy and not record.checking then
                record.checking = true -- evacuation can raise another surface-change event
                if Lab.DeleteLab(surface.name) then pending[index] = nil end
                record.checking = nil
            end
        end
    end
    if storage.retiredLabDeletes == pending and not next(pending) then storage.retiredLabDeletes = nil end
end

local function retire(name, oldMain, oldSandbox)
    local surface, data = game.surfaces[name], storage.labSurfaces[name]
    if not (surface and data and not data.retired and data.forceName == oldMain and data.sandboxForceName == oldSandbox) then return end
    data.retired, data.forceName, data.sandboxForceName = true, nil, nil
    storage.retiredLabDeletes = storage.retiredLabDeletes or {}
    storage.retiredLabDeletes[surface.index] = {surface=surface, data=data}
    Lab.TryRetired()
end

Lab.RetireMerged = retire

function Lab.RetirePrivate(actor)
    for _, shared in pairs(storage.sandboxForces) do if shared.labName == actor.labName then return end end
    retire(actor.labName, actor.forceName, actor.sandboxForceName)
end

-- The pre-deletion event owns disposal: delete_surface may refuse or defer the request.
function Lab.DeleteLab(surfaceName)
    local surface, data = game.surfaces[surfaceName], storage.labSurfaces[surfaceName]
    if not surface or not data or not prepareRemoval(surface) then return false end
    if not surface.valid or game.surfaces[surfaceName] ~= surface or storage.labSurfaces[surfaceName] ~= data then return false end
    log("Deleting Lab: " .. surfaceName)
    return game.delete_surface(surface)
end

function Lab.ReleaseLab(surfaceName)
    local data = storage.labSurfaces[surfaceName]
    if not data then return end
    storage.labSurfaces[surfaceName] = nil
    if data.renamed then
        for index, owner in pairs(storage.players) do
            local player = game.get_player(index)
            if player and owner.labName == surfaceName then owner.labName = Lab.NameFromPlayer(player) end
        end
        for _, owner in pairs(storage.sandboxForces) do
            local force = game.forces[owner.forceName]
            if force and owner.labName == surfaceName then owner.labName = Lab.NameFromForce(force) end
        end
    end
    local inventory = data.equipmentBlueprints
    if inventory and inventory.valid then inventory.destroy() end
end

-- A failed default import must not revoke the owner's ability to repair the
-- template. Registration authorizes edits; a readable template authorizes reset.
function Lab.Registered(surface)
    if not surface or not surface.valid or game.surfaces[surface.name] ~= surface then return end
    local data = storage.labSurfaces[surface.name]
    if data and not data.retired then return data end
end

function Lab.GetEquipmentInventory(surface)
    local data = Lab.Registered(surface)
    local inventory = data and data.equipmentBlueprints
    if inventory and inventory.valid and #inventory > 0 then
        local blueprint = inventory[1]
        if blueprint.valid_for_read and blueprint.is_blueprint then return inventory, data end
    end
end

-- Unlike prefix-based recognition for travel, these mutations require the exact registered lab.
function Lab.GetActorRole(player, surface)
    if not player or not player.valid then return end
    local data = Lab.Registered(surface)
    if not data then return end
    local session = storage.players[player.index]
    if not session or session.pendingControllerReturn or session.entryPending or session.pendingMainForce
        or (storage.pendingLabMerges and storage.pendingLabMerges[data.forceName]) then return end
    if player.force ~= game.forces[data.forceName] and player.force ~= game.forces[data.sandboxForceName] then return end
    local forceLab = storage.sandboxForces[data.sandboxForceName]
    if forceLab and forceLab.labName == surface.name and forceLab.forceName == data.forceName then
        local mainForce = game.forces[data.forceName]
        if mainForce and mainForce.valid
                and (player.force == mainForce or player.force == game.forces[data.sandboxForceName]) then
            return Sandbox.force
        end
        return
    end
    if session.labName == surface.name and session.forceName == data.forceName
            and session.sandboxForceName == data.sandboxForceName then return Sandbox.player end
end

function Lab.CanReset(player, surface)
    local role = Lab.GetActorRole(player, surface)
    if not role then return false, "lab-only" end
    if role == Sandbox.force and settings.global[Settings.onlyAdminsForceReset].value
            and game.is_multiplayer() and not player.admin then
        return false, "only-admins"
    end
    if not Lab.GetEquipmentInventory(surface) then return false, "no-equipment" end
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
    local data = Lab.Registered(surface)
    if not data then return false end
    local inventory = data.equipmentBlueprints
    local replacing = not inventory or not inventory.valid or #inventory == 0
    if replacing then inventory = game.create_inventory(1) end
    if (inventory[1].valid_for_read and not inventory[1].is_blueprint) or not Equipment.Set(inventory, equipmentString) then
        if replacing then inventory.destroy() end
        return false
    end
    if replacing then
        local old = data.equipmentBlueprints
        data.equipmentBlueprints = inventory
        if old and old.valid then old.destroy() end
    end
    -- swap_stack changes the contents without invalidating the slot handle.
    data.equipmentRevision = (data.equipmentRevision or 0) + 1
    return true
end

-- Reset the Lab a Player is currently in
---@param player LuaPlayer
function Lab.Reset(player)
    local surface = player.surface
    if not Lab.CanReset(player, surface) then return false end
    log("Resetting Lab: " .. surface.name)
    if not Teleport.ToCenterOfSurface(player) then return false end
    if player.surface ~= surface or not Lab.CanReset(player, surface) or not prepareRemoval(surface) then return false end
    if not surface.valid or player.surface ~= surface or not Lab.CanReset(player, surface) then return false end
    surface.clear(true) -- do not erase associated characters during a delayed clear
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

    local owner = Lab.Registered(surface)
    if not owner then return false end
    Lab.ExcludeFromMods(surface)
    if Lab.Registered(surface) ~= owner then return false end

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
    if not inventory.valid or not force or not force.valid or Lab.Registered(surface) ~= surfaceData then return false end
    return Equipment.Place(inventory[1], surface, force.name)
end

return Lab
