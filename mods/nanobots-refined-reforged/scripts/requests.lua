local config = require('config')
local move = require('scripts/stack-move')
local M = {}

local function each_inventory(entity, visit)
    for i = 1, entity.get_max_inventory_index() do
        local inv = entity.get_inventory(i)
        if inv and inv.valid and not inv.is_empty() and visit(inv) then return true end
    end
    return false
end

local function occupied() return true end
function M.has_contents(entity)
    return each_inventory(entity, occupied)
end

function M.can_empty(entity, player)
    local bag = player.get_main_inventory()
    if not bag then return false end
    return each_inventory(entity, function(inv)
        if inv == bag then return false end
        for i = 1, #inv do
            local stack = inv[i]
            if stack.valid_for_read and bag.can_insert(stack) then return true end
        end
    end)
end

function M.empty(entity, player)
    local free = player.cheat_mode
    local bag = player.get_main_inventory()
    if not (bag or free) then return false end
    local cleared = false
    local moved = each_inventory(entity, function(inv)
        if inv == bag then return false end
        if free then inv.clear(); cleared = true; return false end
        for i = 1, #inv do
            local stack = inv[i]
            if stack.valid_for_read and move.to_bag(bag, stack, config.MAX_EMPTYING_STACK) > 0 then return true end
        end
    end)
    return moved or cleared
end

function M.target(proxy, player)
    local target = proxy.proxy_target
    if target and target.valid and target.force_index == player.force_index and target.surface_index == proxy.surface_index
        and not target.to_be_deconstructed() then return target end
end

function M.can_remove(proxy, player)
    local target, bag = M.target(proxy, player), player.get_main_inventory()
    if not (target and bag) then return false end
    for _, plan in ipairs(proxy.removal_plan) do
        for _, pointer in ipairs(plan.items.in_inventory or {}) do
            local src = move.slot(target, pointer)
            if move.matches(src, plan.id) and bag.can_insert(src) then return true end
        end
    end
    return false
end

function M.can_insert(proxy, player)
    local bag = player.get_main_inventory()
    if not bag then return false end
    for _, plan in ipairs(proxy.insert_plan) do
        if bag.get_item_count(plan.id) > 0 then return true end
    end
    return false
end

local function remove_slot(entity, id, pointer, bag, free)
    local src = move.slot(entity, pointer)
    if not move.matches(src, id) then return 0 end
    local n = math.min(src.count, pointer.count or 1)
    if free then src.count = src.count - n; return n end
    return move.to_bag(bag, src, math.min(n, config.MAX_EMPTYING_STACK))
end

local function insert_slot(entity, id, pointer, bag, free)
    local dst = move.slot(entity, pointer)
    if not dst or (dst.valid_for_read and not move.matches(dst, id)) then return 0 end
    local n = pointer.count or 1
    if free then
        local proto = prototypes.item[id.name]
        if not proto then return 0 end
        local before = dst.valid_for_read and dst.count or 0
        n = math.min(n, proto.stack_size - before)
        if n <= 0 then return 0 end
        local item = {name=id.name, quality=id.quality or 'normal', count=n}
        if not dst.valid_for_read and not dst.can_set_stack(item) then return 0 end
        dst.transfer_stack(item, n)
        return move.matches(dst, id) and math.max(0, dst.count - before) or 0
    end
    local src = bag and bag.find_item_stack(id)
    return move.transfer(dst, src, math.min(n, config.MAX_FILLING_STACK))
end

-- Only matching equipment ghosts can accept a grid request. Removals from
-- grids have no slot address: leave those in the plan for construction bots.
local function fill_grid(target, plan, player, free, refund)
    local count = plan.items.grid_count or 0
    if count <= 0 then return false end
    local item = prototypes.item[plan.id.name]
    local equipment = item and item.place_as_equipment_result
    local grid = equipment and target.grid
    if not (grid and grid.valid) then return false end
    local paid = 0
    local quality = plan.id.quality or 'normal'
    local bag = not free and player.get_main_inventory()
    local cost = {name=plan.id.name, quality=quality, count=1}
    for _, ghost in ipairs(grid.equipment) do
        if ghost.valid and ghost.type == 'equipment-ghost' and ghost.ghost_name == equipment.name and ghost.quality.name == quality then
            local surface_index, pos = target.surface_index, target.position
            if not free and (not bag or bag.remove(cost) ~= 1) then break end
            local installed = grid.revive(ghost)
            if installed and installed.valid and installed.type ~= 'equipment-ghost' then
                paid = paid + 1
                if not free or paid >= count then break end
            elseif not free then
                refund({item=cost, player=player}, surface_index, pos)
                break
            end
        end
    end
    plan.items.grid_count = count - paid
    return paid > 0
end

-- Process at most one successful ordinary transfer. Keep the order, grid
-- component and every rejected slot, including stale targets in cheat mode.
function M.process(proxy, player, inserting, refund)
    local target = M.target(proxy, player)
    if not target then return false end
    local plans = inserting and proxy.insert_plan or proxy.removal_plan
    local bag, free = player.get_main_inventory(), player.cheat_mode
    if not (bag or free) then return false end
    local work = inserting and insert_slot or remove_slot
    local changed, i = false, 1
    while i <= #plans do
        local plan = plans[i]
        local slots, j = plan.items.in_inventory or {}, 1
        while j <= #slots do
            local pointer = slots[j]
            local n = work(target, plan.id, pointer, bag, free)
            if n > 0 then
                changed = true
                pointer.count = (pointer.count or 1) - n
                if pointer.count <= 0 then table.remove(slots, j) else j = j + 1 end
                if not free then break end
            else j = j + 1 end
        end
        if inserting and (free or not changed) and fill_grid(target, plan, player, free, refund) then changed = true end
        if #slots == 0 then plan.items.in_inventory = nil end
        if #slots == 0 and (plan.items.grid_count or 0) == 0 then table.remove(plans, i) else i = i + 1 end
        if not free and changed then break end
    end
    if changed and proxy.valid and proxy.proxy_target == target then
        if inserting then proxy.insert_plan = plans else proxy.removal_plan = plans end
    end
    return changed
end

return M
