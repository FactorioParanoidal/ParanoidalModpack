-- A paid site is never mined as a second player-owned excavation kit. Let the
-- engine recover the buffered stacks and the ingredients of an in-progress
-- craft, rather than reconstructing them from names or a progress fraction.
local M = {}

local function buffer_size(entity)
    local slots = 1 -- the single, stack-size-one excavation kit
    for i = 1, entity.get_max_inventory_index() do
        local inventory = entity.get_inventory(i)
        if inventory then slots = slots + #inventory end
    end
    local recipe = entity.is_crafting() and entity.get_recipe()
    if recipe then
        for _, ingredient in ipairs(recipe.ingredients) do
            if ingredient.type == 'item' then
                slots = slots + math.ceil(ingredient.amount / prototypes.item[ingredient.name].stack_size)
            end
        end
    end
    return slots
end

local function deliver(inventory, surface, position, force, first, last)
    -- Spill the actual stacks. A result list for an entire inventory cannot tell
    -- us which of two identically named books or damaged items was delivered.
    if surface.valid and force.valid and not inventory.is_empty() then
        for i = first, last do
            local stack = inventory[i]
            if stack.valid_for_read then
                local name, quality, left = stack.name, stack.quality.name, stack.count
                local drops = surface.spill_item_stack{stack = stack, position = position, force = force,
                    enable_looted = true, allow_belts = false, drop_full_stack = true, use_start_position_on_failure = true}
                for _, drop in pairs(drops or {}) do
                    local item = drop.valid and drop.stack
                    if item and item.valid_for_read and item.name == name and item.quality.name == quality then
                        left = left - item.count
                    end
                end
                if left <= 0 then stack.clear() elseif stack.valid_for_read and left < stack.count then stack.count = left end
            end
        end
    end
end

local function return_surplus(inventory, surface, position, force)
    deliver(inventory, surface, position, force, 1, #inventory)
    if inventory.is_empty() then inventory.destroy(); return end
    local retained = storage.rsc_surplus or {}
    storage.rsc_surplus = retained
    retained[#retained + 1] = {inventory = inventory, surface = surface, position = position, force = force, tick = game.tick}
    log('RSC: undelivered construction items retained at tick ' .. game.tick)
    if force.valid then
        local where = surface.valid and ('[gps=' .. position.x .. ',' .. position.y .. ',' .. surface.name .. ']')
            or (position.x .. ', ' .. position.y)
        force.print({'rsc-status.surplus-held', where})
    end
end

-- A retained stack has no second representation. Retry only on an explicit
-- local request, on the same surface and as the same (or merged) force.
-- Never turn this command into a way to send cargo to a different world.
function M.recover(event)
    local player = event.player_index and game.get_player(event.player_index)
    if not player then return end
    local actor, group = player.character, player.permission_group or game.permissions.get_group(0)
    if not (actor and actor.valid and player.controller_type == defines.controllers.character
        and actor.force == player.force and group and group.allows_action(defines.input_action.build)) then
        player.print({'rsc-status.recover-permission'})
        return
    end
    local retained, point = storage.rsc_surplus, actor.position
    for i, row in ipairs(retained or {}) do
        if row.force == actor.force and row.surface == actor.surface and row.inventory.valid
            and (row.position.x - point.x)^2 + (row.position.y - point.y)^2 <= 144 then
            local inventory = row.inventory
            -- The cursor bounds the walk as well as the number of drops. A
            -- large mined inventory can have thousands of unused slots.
            local first = row.cursor or 1
            if first > #inventory then first = 1 end
            local last = math.min(first + 127, #inventory)
            deliver(inventory, row.surface, row.position, row.force, first, last)
            if inventory.is_empty() then
                table.remove(retained, i)
                inventory.destroy()
                if #retained == 0 then storage.rsc_surplus = nil end
                player.print({'rsc-status.recovered'})
            else
                row.cursor = last == #inventory and 1 or last + 1
                if i < #retained then table.remove(retained, i); retained[#retained + 1] = row end
                player.print({'rsc-status.recover-pending'})
            end
            return
        end
    end
    player.print({'rsc-status.recover-none'})
end

-- A pre-project blueprint can revive the old host or a later machine. This
-- is a new placement, never a paid stage. Return only actual cargo and, if
-- stage one could not be allocated, the single kit that bought the placement.
function M.undo_placement(entity, variant, refund)
    local surface, position, force = entity.surface, entity.position, entity.force
    if not refund and not entity.has_items_inside() then return entity.destroy() end
    local slots, contents = 1, {}
    for i = 1, entity.get_max_inventory_index() do
        local inv = entity.get_inventory(i)
        if inv and not inv.is_empty() then
            for j = 1, #inv do
                if inv[j].valid_for_read then contents[#contents + 1] = inv[j]; slots = slots + 1 end
            end
        end
    end
    local buffer = game.create_inventory(slots)
    for i, stack in ipairs(contents) do buffer[i].set_stack(stack) end
    if refund then buffer[slots].set_stack{name = variant.kit, count = 1, quality = entity.quality.name} end
    if not entity.destroy() then buffer.destroy(); return false end
    return_surplus(buffer, surface, position, force)
    return true
end

function M.retire(entity, variant)
    if not entity.valid or entity.item_request_proxy or entity.to_be_deconstructed() or entity.to_be_upgraded()
        or not entity.can_be_destroyed() then return false end
    -- Stage two is continuously piped. Requiring its input to be empty
    -- would deadlock an automated build. Leave its fluid handling to native
    -- mining; only item stacks enter the script's return inventory.
    if not entity.has_items_inside() and not entity.is_crafting() and entity.get_fluid_count() == 0 then
        return entity.destroy()
    end
    local products = entity.prototype.mineable_properties.products
    local roll = products and products[1] and products[1].shared_probability
    if not products or #products ~= 1 or products[1].type ~= 'item' or products[1].name ~= variant.kit
        or (roll and (roll.min ~= 0 or roll.max ~= 1))
        or products[1].amount ~= 1 or (products[1].probability or 1) ~= 1
        or (products[1].independent_probability or 1) ~= 1 or (products[1].extra_count_fraction or 0) ~= 0 then
        -- Do not silently mint a different mod's replacement mining product.
        return false
    end
    local slots = buffer_size(entity)
    if slots > 65535 then return false end
    local surface, position, force = entity.surface, entity.position, entity.force
    local quality = entity.quality.name
    local inventory = game.create_inventory(slots)
    local mined = entity.mine{inventory = inventory, ignore_minable = true, raise_destroyed = false, force = false}
    if mined then
        for i = 1, #inventory do
            local stack = inventory[i]
            if stack.valid_for_read and stack.name == variant.kit and stack.quality.name == quality then
                if stack.count == 1 then stack.clear() else stack.count = stack.count - 1 end
                break
            end
        end
    end
    -- Even an unsuccessful native mine may have moved some inventory contents.
    -- Only the actual stacks in this inventory are returned, never a copy.
    return_surplus(inventory, surface, position, force)
    return mined
end

return M
