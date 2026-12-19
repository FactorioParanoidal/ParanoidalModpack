-- Physical stacks, not reward definitions. Transfer their data (wear, spoilage,
-- equipment, tags) and keep an unplaced remainder across removal of its owner.
local util = require("scripts.util")
local M = {}

local function spill(surface, position, stack)
    local left = stack.count
    local dropped = surface.spill_item_stack({position = position, stack = stack, drop_full_stack = true,
        enable_looted = true, allow_belts = false, use_start_position_on_failure = true})
    for _, item in ipairs(dropped) do
        if item.valid and item.stack.valid_for_read then left = left - item.stack.count end
    end
    if left <= 0 then stack.clear() else stack.count = left end
end

function M.unload(state, surface, position, stack)
    spill(surface, position, stack)
    if not stack.valid_for_read then return true end
    local buffer = game.create_inventory(1)
    local slot = buffer[1]
    if not slot.swap_stack(stack) then
        if not slot.set_stack(stack) then
            buffer.destroy()
            log("zzzparanoidal-start-bnl: could not move cargo " .. stack.name .. " from " .. util.gps(position, surface))
            return false
        end
        stack.clear()
    end
    state.mining_cargo = state.mining_cargo or {}
    table.insert(state.mining_cargo, {surface = surface, position = position, inventory = buffer})
    return true
end

-- Use the original mining_cargo schema on both old and new maps. Retry only
-- on a join or the next actual operation, not on a permanent timer.
function M.recover(state)
    local pending = state.mining_cargo
    if not pending then return end
    local kept = 0
    for i = 1, #pending do
        local record = pending[i]
        local inventory = record.inventory
        if inventory and inventory.valid then
            local stack = inventory[1]
            local surface = record.surface and record.surface.valid and record.surface or game.surfaces.nauvis
            if stack.valid_for_read and surface then
                local position = surface == record.surface and record.position or util.ship_position()
                spill(surface, position, stack)
            end
            if stack.valid_for_read then
                kept = kept + 1
                pending[kept] = record
            else
                inventory.destroy()
            end
        end
    end
    for i = kept + 1, #pending do pending[i] = nil end
    if kept == 0 then state.mining_cargo = nil end
end

-- Plain stacks only. A stack split off the tail does not get a second copy
-- of a partly spent magazine or tool.
function M.definition(stack, count, quality)
    local result = {name = stack.name, count = count, health = stack.health,
        quality = quality or stack.quality.name, spoil_percent = stack.spoil_percent}
    if count == stack.count then
        if stack.is_ammo then result.ammo = stack.ammo end
        if stack.is_tool or stack.is_repair_tool then result.durability = stack.durability end
    end
    return result
end

return M
