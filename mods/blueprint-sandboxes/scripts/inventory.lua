-- Inventory-related methods
local Inventory = {}

-- The controller's cursor, not the physical character's inventory, is the
-- source. A library record can have no corresponding physical cursor stack.
function Inventory.GetCursorBlueprintString(player)
    if not player.is_cursor_blueprint() then return end
    local record = player.cursor_record
    if record and record.valid then
        if not record.is_preview then return record.export_record() end
    else
        local stack = player.cursor_stack
        if stack and stack.valid and stack.valid_for_read and (stack.is_blueprint or stack.is_blueprint_book) then
            return stack.export_stack()
        end
    end
    player.print{"messages.blueprint-in-cursor-from-library"}
end

-- Whether a Player's Cursor can non-destructively be replaced
---@param player LuaPlayer
function Inventory.WasCursorSafelyCleared(player)
    local cursor = player and player.cursor_stack
    if not (cursor and cursor.valid) then return false end
    if player.is_cursor_empty() then return true end
    if player.cursor_stack_temporary then return false end
    if not player.clear_cursor() or not player.valid then return false end
    local current = player.cursor_stack
    return current and current.valid and player.is_cursor_empty()
end

-- Whether a Player's Inventory is vulnerable to going missing due to lack of a body
function Inventory.ShouldPersist(controller)
    return controller ~= nil and (controller == defines.controllers.god or controller == defines.controllers.editor)
end

-- Ensure a Player's Inventory isn't full
---@param player LuaPlayer
function Inventory.Prune(player)
    local inventory = player.get_main_inventory()
    if not inventory then
        return
    end

    if #inventory > 0 and inventory.count_empty_stacks() == 0 and inventory[#inventory].valid_for_read then
        player.create_local_flying_text({
            text = {"messages.god-inventory-almost-full"},
            position = player.position,
        })
        local stack = inventory[#inventory]
        local left, name, quality = stack.count, stack.name, stack.quality.name
        local drops = player.surface.spill_item_stack({
            position = player.position,
            stack = stack,
            allow_belts = false,
            drop_full_stack = true,
        })
        for _, drop in ipairs(drops) do
            local item = drop.valid and drop.stack
            if item and item.valid_for_read and item.name == name and item.quality.name == quality then
                left = left - item.count
            end
        end
        if left <= 0 then stack.clear() elseif stack.valid_for_read and left < stack.count then stack.count = left end
    end
end

-- Create a backing inventory the same size as another
---@param from LuaInventory
function Inventory.Initialize(from)
    if not from then
        return nil
    end
    return game.create_inventory(#from)
end

-- Persist one Inventory into another mod-created one
---@param from LuaInventory
---@param to LuaInventory | nil
function Inventory.Persist(from, to)
    if not from then
        return nil
    end
    local size = #from
    if not to then
        to = game.create_inventory(size)
    elseif #to ~= size then
        to.resize(size)
    end
    if from.is_empty() then
        to.clear()
    else
        for i = 1, size do
            to[i].set_stack(from[i])
        end
    end
    return to
end

-- Restore one Inventory into another
---@param from LuaInventory
---@param to LuaInventory
function Inventory.Restore(from, to)
    if not from or not to then
        return
    end
    local transition = math.min(#from, #to)
    for i = 1, transition do
        to[i].set_stack(from[i])
    end
    if transition < #to then
        for i = transition + 1, #to do
            to[i].set_stack()
        end
    end
end

-- The lab can keep a template. A real God/editor inventory, however, must
-- only ever have one owner, including while a controller change is refused.
function Inventory.Hold(from)
    if not (from and from.valid) or from.is_empty() then return nil, true end
    local held = game.create_inventory(#from)
    for i = 1, #held do
        if not from.valid or i > #from then return held, false end
        local source = from[i]
        if source.valid_for_read and not held[i].swap_stack(source) then return held, false end
    end
    return held, from.valid and from.is_empty()
end

-- Only fill vacancies. In particular a retry can find new, real items in
-- slots that were empty when the first attempt restored the controller.
function Inventory.MoveSnapshot(from, to)
    if not (to and to.valid) then return end
    for i = 1, math.min(#from, #to) do
        local source, target = from[i], to[i]
        if source.valid_for_read and not target.valid_for_read then target.swap_stack(source) end
    end
end

function Inventory.KeepRemainder(data, backup)
    if not (backup and backup.valid) then return false end
    if backup.is_empty() then backup.destroy(); return false end
    local pending = data.inventoryReturn or {}
    pending[#pending + 1] = backup
    data.inventoryReturn = pending
    return true
end

function Inventory.ReturnRemaining(from, to)
    for i = 1, #from do
        local source = from[i]
        if source.valid_for_read then to.transfer_from_stack(source) end
    end
end

-- A real return is neither a sandbox snapshot nor property of the next user
-- of this player index. Keep only the outstanding stacks for manual recovery.
function Inventory.RetireReturns(data, index)
    local kept = {}
    local function retain(inventory)
        if not (inventory and inventory.valid) then return end
        if inventory.is_empty() then inventory.destroy() else kept[#kept + 1] = inventory end
    end
    if data.preSandboxInventory then
        if data.insideSandbox or data.pendingControllerReturn or data.entryPending then retain(data.preSandboxInventory)
        elseif data.preSandboxInventory.valid then data.preSandboxInventory.destroy() end
    end
    for _, inventory in ipairs(data.inventoryReturn or {}) do retain(inventory) end
    if not kept[1] then return end
    local archive = storage.unclaimedReturns or {}
    storage.unclaimedReturns = archive
    archive[#archive + 1] = { formerIndex = index, forceName = data.preSandboxForceName or data.forceName,
        tick = game.tick, inventories = kept }
    log("Blueprint Sandboxes: retained unclaimed real items for removed player " .. index)
end

return Inventory
