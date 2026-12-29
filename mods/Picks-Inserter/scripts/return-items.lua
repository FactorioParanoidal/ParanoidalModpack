-- Picklocks Inserter, Copyright (c) 2019-2026 Picklock. GPL-3.0-or-later.
-- Inventory transfers debit the hand themselves. Belts and spills instead
-- consume a stack description; account for those copies at the destination.
local inv = defines.inventory
local status = defines.entity_status
local containers = {
    container = inv.chest, ['logistic-container'] = inv.chest, ['infinity-container'] = inv.chest,
    ['linked-container'] = inv.linked_container_main, ['proxy-container'] = inv.proxy_main,
    ['cargo-wagon'] = inv.cargo_wagon,
}
local source_slots = {
    ['assembling-machine'] = inv.crafter_output, furnace = inv.crafter_output,
    car = inv.car_trunk, lab = inv.lab_input, ['spider-vehicle'] = inv.spider_trunk,
}
local belts = {
    ['transport-belt'] = true, ['underground-belt'] = true, splitter = true,
    ['lane-splitter'] = true, loader = true, ['loader-1x1'] = true, ['linked-belt'] = true,
}

local function plain(stack)
    return stack.health == 1 and stack.spoil_tick == 0 and not stack.item
        and not stack.is_tool and not stack.is_ammo
end

local function debit(stack, n)
    if n <= 0 then return end
    local count = stack.count
    if n >= count then stack.clear() else stack.count = count - n end
end

local function to_belt(belt, stack)
    local one
    if plain(stack) then one = {name = stack.name, quality = stack.quality.name, count = 1} end
    for id = 1, belt.get_max_transport_line_index() do
        local line = belt.get_transport_line(id)
        if line.valid then
            -- Preserve the original four probes per line, clipped to short corners.
            for at = 0, math.min(1, line.line_length), 0.28125 do
                if line.can_insert_at(at) then
                    local before = line.get_item_count()
                    local ok = line.insert_at(at, stack)
                    local moved = line.get_item_count() - before
                    if not ok and moved == 0 and one and line.insert_at(at, one) then moved = 1 end
                    debit(stack, moved)
                    if not stack.valid_for_read then return end
                end
            end
        end
    end
end

local function to_ground(target, stack)
    if not plain(stack) then return end
    local spilled = target.surface.spill_item_stack{
        position = target.position, stack = stack, allow_belts = false, drop_full_stack = true,
    }
    local moved = 0
    for i = 1, #spilled do
        local ground = spilled[i]
        if ground.valid then
            local out = ground.stack
            if out.valid_for_read and out.name == stack.name and out.quality == stack.quality then
                moved = moved + out.count
            end
        end
    end
    debit(stack, moved)
end

local function to_inventory(target, kind, stack, unlock)
    local container = containers[kind]
    local slot = container or source_slots[kind]
    local inventory
    if slot then
        inventory = target.get_inventory(slot)
    else
        inventory = target.get_output_inventory()
        if not inventory then
            local burner = target.burner
            if burner then inventory = burner.burnt_result_inventory end
        end
    end
    if inventory then
        local bar = container and unlock and inventory.supports_bar() and inventory.get_bar()
        if bar and bar <= #inventory then
            inventory.set_bar()
            inventory.transfer_from_stack(stack)
            inventory.set_bar(bar)
        else
            inventory.transfer_from_stack(stack)
        end
    end
    if stack.valid_for_read and kind == 'mining-drill' then
        local fuel = target.get_inventory(inv.fuel)
        if fuel and fuel ~= inventory then fuel.transfer_from_stack(stack) end
    end
end

return function(arm, options, unloading)
    if not (arm.valid and arm.active) then return end
    local stack = arm.held_stack
    if not stack.valid_for_read then return end
    local source, state = arm.pickup_target, arm.status
    if not source and state ~= status.waiting_for_train then return end
    if state ~= status.waiting_for_space_in_destination and state ~= status.waiting_for_train then
        -- An arm crossing the destination tile is not yet a blocked arm.
        local drop, held = arm.drop_position, arm.held_stack_position
        if drop.x ~= held.x or drop.y ~= held.y then return end
    end
    if source and source.valid then
        local kind = source.type
        if kind == 'cargo-wagon' then unloading = true end
        if belts[kind] then to_belt(source, stack)
        elseif kind == 'item-entity' then to_ground(source, stack)
        else to_inventory(source, kind, stack, options.PI_temp_unlock) end
    end
    -- Deliberate user option: only a remainder, never cargo being unloaded.
    if options.PI_clear_inserter and not unloading and stack.valid_for_read then stack.clear() end
end
