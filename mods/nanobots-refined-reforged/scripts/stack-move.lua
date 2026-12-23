-- Work with the physical slot. insert(definition) followed by remove(name)
-- can take another stack and cannot reproduce books, stored grids or wear.
local M = {}

function M.matches(stack, id)
    return stack and stack.valid and stack.valid_for_read and stack.name == id.name
        and stack.quality.name == (id.quality or 'normal')
end

function M.slot(entity, pointer)
    local inv = entity.get_inventory(pointer.inventory)
    local i = pointer.stack + 1 -- blueprint indices are zero-based
    if inv and inv.valid and i >= 1 and i <= #inv then return inv[i] end
end

function M.transfer(dst, src, limit)
    if not (dst and dst.valid and src and src.valid and src.valid_for_read) then return 0 end
    local n = math.min(src.count, limit)
    if n <= 0 then return 0 end
    local before = dst.valid_for_read and dst.count or 0
    if before == 0 then
        if not dst.can_set_stack(src) then return 0 end
        if n == src.count and dst.swap_stack(src) then return n end
    elseif dst.name ~= src.name or dst.quality ~= src.quality then
        return 0
    end
    local id = {name=src.name, quality=src.quality.name}
    local stock = src.count
    if dst.transfer_stack(src, n) then return n end
    -- false includes a partial transfer. One side may be an auto-sorting bag.
    local gain = M.matches(dst, id) and dst.count - before or 0
    local loss = M.matches(src, id) and stock - src.count or 0
    return math.min(n, math.max(0, gain, loss))
end

-- One move per shot. Prefer a merge for ordinary stock, but do not let an
-- incompatible partial stack block free filtered slots or a later match.
function M.to_bag(bag, src, limit)
    if not (bag and bag.valid and src and src.valid_for_read and bag.can_insert(src)) then return 0 end
    local id = {name=src.name, quality=src.quality.name}
    local stack_size = src.prototype.stack_size
    local first, first_index
    if stack_size > 1 then
        first, first_index = bag.find_item_stack(id)
        if first and first.count < stack_size then
            local moved = M.transfer(first, src, limit)
            if moved > 0 then return moved end
        end
    end
    local empty = bag.find_empty_stack(id)
    if empty then
        local moved = M.transfer(empty, src, limit)
        if moved > 0 then return moved end
    end
    if first then
        for i = first_index + 1, #bag do
            local stack = bag[i]
            if M.matches(stack, id) and stack.count < stack_size then
                local moved = M.transfer(stack, src, limit)
                if moved > 0 then return moved end
            end
        end
    end
    return 0
end

return M
