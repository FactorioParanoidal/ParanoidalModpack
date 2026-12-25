-- Scripted placement shared by the hover tool and the belt brush.
local lib = require('utils/lib')
local M = {}

-- A disconnected quality branch is not a free substitute. In particular all
-- defect tiers share level 0 with normal; compare by the actual next links.
local chains = {}
local function chain(minimum)
    local found = chains[minimum.name]
    if found then return found end
    found = {accepts = {}}
    chains[minimum.name] = found
    local current = minimum
    while current and not found.accepts[current.name] do
        found[#found + 1] = current.name
        found.accepts[current.name] = true
        current = current.next
    end
    return found
end

function M.matches(quality, minimum, allow_better)
    return quality == minimum or (allow_better and chain(minimum).accepts[quality.name])
end

function M.cost(prototype, name)
    for _, item in ipairs(prototype.items_to_place_this or {}) do
        if item.name == name then return item.count or 1 end
    end
end

local function payment(inventory, item, minimum, allow_better)
    local cost = item.count or 1
    if not allow_better then
        local id = {name = item.name, quality = minimum.name}
        if inventory.get_item_count(id) < cost then return end
        id.count = cost
        return {id}
    end
    local available = inventory.get_item_quality_counts(item.name)
    local parts = {}
    for _, quality in ipairs(chain(minimum)) do
        local count = math.min(cost, available[quality] or 0)
        if count > 0 then
            parts[#parts + 1] = {name = item.name, quality = quality, count = count}
            cost = cost - count
            if cost == 0 then return parts end
        end
    end
end

local function revive(player, ghost, inventory, parts, cursor, cost, silent)
    local tags = ghost.tags
    -- Defer the synchronous public event until payment. A failed revive does
    -- not consume anything, and a listener cannot take the reserved ingredients.
    local perform = silent and ghost.silent_revive or ghost.revive
    local _, built = perform {overflow = inventory}
    if not built then return false end
    if cursor then
        if cursor.count == cost then cursor.clear() else cursor.count = cursor.count - cost end
    else
        for _, part in ipairs(parts) do inventory.remove(part) end
    end
    script.raise_script_revive {entity = built, tags = tags}
    if not silent then lib.satisfy_requests(player, built) end
    return true
end

function M.from_inventory(player, ghost, allow_better, silent)
    local inventory = player.get_main_inventory()
    if not inventory then return false end
    for _, item in ipairs(ghost.ghost_prototype.items_to_place_this or {}) do
        local parts = payment(inventory, item, ghost.quality, allow_better)
        if parts then return revive(player, ghost, inventory, parts, nil, nil, silent) end
    end
    return false
end

function M.from_cursor(player, ghost, stack, cost)
    if stack.count < cost then return false end
    return revive(player, ghost, player.get_main_inventory(), nil, stack, cost, false)
end

local function refund(buffer, player, cursor, surface, position)
    local held = buffer[1]
    if held.valid_for_read and cursor.valid then cursor.transfer_stack(held) end
    if held.valid_for_read and player.valid then
        local inventory = player.get_main_inventory()
        if inventory then inventory.transfer_from_stack(held) end
    end
    if held.valid_for_read then
        surface.spill_item_stack {position = position, stack = held, enable_looted = true, allow_belts = false}
    end
    buffer.destroy()
end

-- apply_upgrade raises destroy/build callbacks before it returns. Reserve the
-- real cursor items separately; a paired underground upgrade can cost twice.
function M.upgrade(player, entity, stack, target, cost)
    local paired = entity.type == 'underground-belt' and entity.underground_belt_neighbour
    local reserve = cost
    if paired and paired.valid then
        local other_target = paired.get_upgrade_target()
        if other_target and other_target ~= target then return end
        reserve = cost * 2
    end
    if stack.count < reserve then return end
    local surface, position = entity.surface, entity.position
    local buffer = game.create_inventory(1)
    local held = buffer[1]
    if not held.transfer_stack(stack, reserve) then
        refund(buffer, player, stack, surface, position)
        return
    end
    local first, second = entity.apply_upgrade(nil, player.get_main_inventory())
    if first then
        local spent = second and cost * 2 or cost
        if held.count <= spent then held.clear() else held.count = held.count - spent end
    end
    refund(buffer, player, stack, surface, position)
    if first then lib.satisfy_requests(player, first) end
    if second then lib.satisfy_requests(player, second) end
end

return M
