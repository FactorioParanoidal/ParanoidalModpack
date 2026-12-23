-- Reserve the actual slots, not a reconstruction of the items. Nothing is
-- debited until the pipe and any required cover exist, before raising events.
local stock = {}

function stock.price(prototype, name)
    for _, item in pairs(prototype.items_to_place_this or {}) do
        if item.name == name and item.count > 0 then return item.count end
    end
end

-- Preserve the established priority: normal stock, then the quality of the
-- underground, then another carried quality. Never combine qualities for one build.
function stock.quality(inventory, name, preferred, amount)
    if not (inventory and inventory.valid and name and amount) then return end
    if inventory.get_item_count(name) >= amount then return "normal" end
    if preferred and preferred ~= "normal" and inventory.get_item_count{name = name, quality = preferred} >= amount then
        return preferred
    end
    for _, entry in pairs(inventory.get_contents()) do
        if entry.name == name and entry.count >= amount then return entry.quality end
    end
end

function stock.reserve(inventory, name, quality, count)
    if not (inventory and inventory.valid and count and quality) then return end
    local stack = inventory.find_item_stack{name = name, quality = quality}
    if not (stack and stack.valid_for_read) then return end
    local plan = {name = name, quality = quality, slots = {}, health = stack.health}
    if stack.count >= count then
        plan.slots[1] = {stack = stack, amount = count}
        return plan
    end
    local health, remaining = 0, count
    for i = 1, #inventory do
        local item = inventory[i]
        if item.valid_for_read and item.name == name and item.quality.name == quality then
            local amount = math.min(item.count, remaining)
            plan.slots[#plan.slots + 1] = {stack = item, amount = amount}
            remaining = remaining - amount
            health = health + amount * item.health
            if remaining == 0 then
                plan.health = health / count
                return plan
            end
        end
    end
end

function stock.available(plan)
    if not plan then return true end
    for _, slot in ipairs(plan.slots) do
        local item = slot.stack
        if not (item.valid and item.valid_for_read and item.name == plan.name
            and item.quality.name == plan.quality and item.count >= slot.amount) then return false end
    end
    return true
end

function stock.consume(plan)
    if not plan then return end
    for _, slot in ipairs(plan.slots) do slot.stack.count = slot.stack.count - slot.amount end
end

-- Old saves can contain refunds from the former debit-before-create path.
-- Never spill the part already accepted into the player's inventory.
function stock.flush(player)
    local pending = storage.pending_refunds
    local queue = pending and pending[player.index]
    if not queue then return end
    local inventory, surface, position = player.get_main_inventory(), player.physical_surface, player.physical_position
    local undelivered = {}
    for _, stack in ipairs(queue) do
        if prototypes.item[stack.name] and (not stack.quality or prototypes.quality[stack.quality]) then
            local inserted = inventory and inventory.valid and inventory.insert(stack) or 0
            if inserted < stack.count then
                stack.count = stack.count - inserted
                local spilled = surface and surface.valid and surface.spill_item_stack{
                    position = position, stack = stack, enable_looted = true, allow_belts = false,
                    use_start_position_on_failure = true, drop_full_stack = true,
                }
                if not spilled or #spilled == 0 then undelivered[#undelivered + 1] = stack end
            end
        else
            undelivered[#undelivered + 1] = stack
        end
    end
    pending[player.index] = #undelivered > 0 and undelivered or nil
end

return stock
