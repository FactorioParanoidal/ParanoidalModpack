-- Equipment-related methods
local Equipment = {}

-- Initializes an Inventory for the default equipment Blueprint(s)
---@param default string
---@return LuaInventory
function Equipment.Init(default)
    local equipment = game.create_inventory(1)
    if not Equipment.Set(equipment, default) then
        log("Blueprint Sandboxes: default equipment was not imported; a replacement can be selected in lab properties")
    end
    return equipment
end

-- Validate in a disposable slot, never by importing over the registered blueprint.
local function import_single(value, target)
    local scratch = game.create_inventory(1)
    local slot = scratch[1]
    local ok, status = pcall(function() return slot.import_stack(value) end)
    local valid = ok and status == 0 and slot.valid_for_read and slot.is_blueprint
    if valid and target then valid = target.swap_stack(slot) end
    scratch.destroy()
    return valid
end

function Equipment.IsSingleBlueprint(value) return import_single(value) end

function Equipment.SetCursor(cursor, value)
    if not cursor.valid or cursor.valid_for_read or type(value) ~= "string" then return false end
    return import_single(value, cursor)
end

-- Updates the default equipment Blueprint(s)
---@param equipment LuaInventory
---@param default string
function Equipment.Set(equipment, default)
    return import_single(default, equipment[1])
end

--[[
Before 1.1.87, there was a bug that did not correctly forcefully generate
chunks for surfaces with the Lab Tiles setting, which required us to
fix those tiles after generation but before placing the Blueprint.
This but was fixed in 1.1.87, however, it introduced another bug where
building a blueprint then did not immediately work on those tiles,
but building entities seemed to, since the forceful generation was not working.
In 2.0.24, this was finally fixed for real, but apparently the fog-of-war setting
is inverted, so it may break in the future if that API changes.
]]
---@param stack LuaItemStack
---@param surface LuaSurface
---@param forceName ForceID
function Equipment.Place(stack, surface, forceName)
    local inventory, owner = Lab.GetEquipmentInventory(surface)
    if not inventory or inventory[1] ~= stack then return false end
    local revision, epoch, force = owner.equipmentRevision, owner.orderEpoch, game.forces[forceName]
    local generation = (owner.equipmentGeneration or 0) + 1
    owner.equipmentGeneration = generation
    -- Both chunk generation and tile placement may trigger a reset, a force
    -- transfer or an edit in the same blueprint slot.
    local function stillOwned()
        local current, data = Lab.GetEquipmentInventory(surface)
        return current == inventory and data == owner and data.orderEpoch == epoch and data.equipmentRevision == revision
            and data.equipmentGeneration == generation and stack.valid and stack.valid_for_read
            and force and force.valid and game.forces[forceName] == force
            and (Isolation.IsFull() and data.sandboxForceName or data.forceName) == forceName
    end
    if not stillOwned() then return false end
    local tiles = stack.get_blueprint_tiles()
    local hasEntities = Equipment.Prepare(stack, surface, tiles)
    if not stillOwned() then return false end
    return Equipment.BuildBlueprint(stack, surface, forceName, tiles, stillOwned, hasEntities)
end

-- Prepares a Surface for an Equipment Blueprint
---@param stack LuaItemStack
---@param surface LuaSurface
function Equipment.Prepare(stack, surface, tiles)
    -- A single far-away tile must not generate the square from the origin to it.
    -- Keep a margin around each occupied chunk, including the arrival point.
    local requested = {}
    local function request(p)
        local x, y = math.floor(p.x / 32), math.floor(p.y / 32)
        local row = requested[y]
        if not row then row = {}; requested[y] = row end
        if row[x] then return end
        row[x] = true
        surface.request_to_generate_chunks(p, 1)
    end
    request{x = 0, y = 0}
    local entities = stack.get_blueprint_entities()
    for _, entity in ipairs(entities or {}) do request(entity.position) end
    for _, tile in ipairs(tiles or {}) do request(tile.position) end
    surface.force_generate_chunk_requests()
    return entities ~= nil and #entities > 0
end

-- Applies an Equipment Blueprint to a Surface
---@param stack LuaItemStack
---@param surface LuaSurface
---@param forceName ForceID
function Equipment.BuildBlueprint(stack, surface, forceName, tiles, stillOwned, hasEntities)
    if tiles then
        surface.set_tiles(tiles, true, true, true, true)
        if not stillOwned() then return false end
    end

    -- Finally, we can place the Blueprint
    local created = stack.build_blueprint({
        surface = surface.name,
        force = forceName,
        position = { 0, 0 },
        build_mode = defines.build_mode.superforced,
        skip_fog_of_war = false, -- This works BACKWARDS??
        raise_built = true,
    })

    -- Instant builders can invalidate every returned ghost. Only an empty list
    -- means that no entity placement was reported. Never replay a partial build.
    if not stillOwned() then return false end
    if hasEntities and not next(created) then
        log("Blueprint Sandboxes: no equipment ghosts reported for " .. surface.name)
        return false
    end
    return true
end

return Equipment
