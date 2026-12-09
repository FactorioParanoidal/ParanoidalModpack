-- The selected physical stack supplies the condition and the debit. A cost of
-- several from one homogeneous stack is unambiguous; keep the existing bulk
-- selection across slots rather than inventing a mixed-condition rule.
local M = {}

function M.take(inventory, costs, take_bulk)
    if not inventory then return end
    for _, cost in pairs(costs) do
        local n = cost.count
        local src = n > 0 and inventory.find_item_stack{name=cost.name, quality=cost.quality}
        if src and (n == 1 or (src.count >= n and inventory.get_item_count(cost) == src.count)) then
            local item = {name=src.name, quality=src.quality.name, count=n, health=src.health}
            -- Full-condition plain stock has no extra instance data. Ordinary builds
            -- need no inventory per projectile; damaged or special items keep theirs.
            if src.prototype.type == 'item' and not src.item and not src.item_number and src.spoil_tick == 0 then
                src.count = src.count - n
                return item, nil, true
            end
            local box = game.create_inventory(1)
            local dst = box[1]
            if src.count == n then dst.swap_stack(src) else dst.transfer_stack(src, n) end
            if dst.valid_for_read then
                item.count = dst.count
                return item, box, true, item.count ~= n -- refund a short move; never launch it
            end
            box.destroy()
        elseif n ~= 1 then
            local old = take_bulk({cost}, inventory)
            if old then return old end
        end
    end
end

-- A numbered or data-bearing item is the receipt; never refund it from a plain definition.
function M.matches(box, item)
    if not box then return true end
    if not box.valid then return false end
    local stack = box[1]
    return stack.valid_for_read and stack.count == item.count and stack.name == item.name and stack.quality.name == item.quality
end

function M.to_player(box, player)
    if not box.valid then return false end
    local src = box[1]
    if not src.valid_for_read then box.destroy(); return true end
    local bag = player.get_main_inventory()
    if not (bag and bag.can_insert(src)) then return false end
    local empty = bag.find_empty_stack{name=src.name, quality=src.quality.name}
    if empty and empty.swap_stack(src) then box.destroy(); return true end
    -- With no empty slot, only native stackable matches in the admitted main inventory.
    for i = 1, #bag do
        local dst = bag[i]
        if dst.valid_for_read and dst.name == src.name and dst.quality == src.quality then
            dst.transfer_stack(src, src.count)
            if not src.valid_for_read then box.destroy(); return true end
        end
    end
    return false
end

function M.to_ground(box, surface, position)
    if not box.valid then return false end
    local src = box[1]
    if not src.valid_for_read then box.destroy(); return true end
    -- Spill one placeholder at an engine-approved location, then swap in the original.
    -- This preserves item identity instead of manufacturing a second tagged item.
    local drops = surface.spill_item_stack{position=position, stack={name=src.name,quality=src.quality.name,count=1},
        enable_looted=true, allow_belts=false, drop_full_stack=true, use_start_position_on_failure=true}
    local drop = drops[1]
    if drop and drop.valid and drop.stack.swap_stack(src) then box.destroy(); return true end
    if drop and drop.valid then drop.destroy() end
    return false
end

return M
