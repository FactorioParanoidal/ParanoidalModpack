-- Reserve the cost, not a prototype estimate. Existing one-slot receipts are
-- also valid multi-slot receipts. A short debit is refundable but never payable.
local move = require('scripts/stack-move')
local M = {}

local function available(inv, cost)
    local proto = prototypes.item[cost.name]
    if not (proto and cost.count and cost.count > 0) then return end
    local id = {name=cost.name, quality=cost.quality or 'normal'}
    if inv.get_item_count(id) >= cost.count then return id end
end

function M.can_pay(inv, costs)
    if not (inv and inv.valid) then return false end
    for _, cost in ipairs(costs) do
        if available(inv, cost) then return true end
    end
    return false
end

local function reserve(inv, id, n, use_stored)
    local first = inv.find_item_stack(id)
    if not first then return end
    -- Ghost revival has no item= parameter. A mined vehicle with stored
    -- equipment or settings must not be reduced to an anonymous shell.
    if first.item and not use_stored and first.type == 'item-with-entity-data' then return end
    local item = {name=id.name, quality=id.quality, count=n, health=first.health}
    if first.count >= n and first.type == 'item' and not first.item and not first.item_number and first.spoil_tick == 0 then
        first.count = first.count - n
        return {item=item, from_stack=true}, true
    end

    -- Take split costs in inventory order. Never blend unlike conditions into
    -- a new, undamaged entity or manufacture a plain definition for a refund.
    local slots = math.min(n, #inv)
    local box = game.create_inventory(first.count >= n and 1 or slots)
    local taken = 0
    for i = 1, #box do
        local src = inv.find_item_stack(id)
        if not src or src.health ~= item.health or (src.item and src.type == 'item-with-entity-data' and (not use_stored or n > 1)) then break end
        local amount = math.min(n - taken, src.count)
        move.transfer(box[i], src, amount)
        if not box[i].valid_for_read then break end
        taken = taken + box[i].count
        if taken >= n or box[i].count ~= amount then break end
    end
    if taken == 0 then box.destroy(); return end
    item.count = taken
    return {item=item, from_stack=true, payment_box=box}, taken == n
end

function M.take(inv, costs, use_stored)
    if not (inv and inv.valid) then return end
    for _, cost in ipairs(costs) do
        local id = available(inv, cost)
        if id then
            local receipt, complete = reserve(inv, id, cost.count, use_stored)
            if receipt then return receipt, complete end
        end
    end
end

function M.matches(data)
    local box, item = data.payment_box, data.item
    if not box then return true end
    if not (box.valid and item) then return false end
    local count = 0
    for i = 1, #box do
        local stack = box[i]
        if stack.valid_for_read then
            if not move.matches(stack, item) then return false end
            count = count + stack.count
        end
    end
    return count == item.count
end

function M.consume(data)
    local box = data.payment_box
    data.item, data.payment_box = nil, nil
    if box and box.valid then box.destroy() end
end

function M.to_player(box, player)
    if not box.valid then return false end
    local bag = player.get_main_inventory()
    if not bag then return false end
    for i = 1, #box do
        local src = box[i]
        while src.valid_for_read do
            local n = src.count
            if move.to_bag(bag, src, n) <= 0 or (src.valid_for_read and src.count >= n) then return false end
        end
    end
    box.destroy()
    return true
end

function M.to_ground(box, surface, position)
    if not box.valid then return false end
    for i = 1, #box do
        local src = box[i]
        if src.valid_for_read then
            -- Swap into a new, engine-positioned ground entity: a copy would
            -- give numbered or labelled items a different identity.
            local drops = surface.spill_item_stack{position=position, stack={name=src.name, quality=src.quality.name, count=1},
                enable_looted=true, allow_belts=false, drop_full_stack=true, use_start_position_on_failure=true}
            local drop = drops[1]
            if not (drop and drop.valid) then return false end
            if not drop.stack.swap_stack(src) then
                if drop.valid then drop.destroy() end
                return false
            end
            src.clear() -- the placeholder, not the original; other slots may still fail
        end
    end
    box.destroy()
    return true
end

return M
