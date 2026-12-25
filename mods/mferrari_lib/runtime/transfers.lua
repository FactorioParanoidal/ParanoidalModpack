-- Inventory and build-event helpers exported by utils.lua. A transfer drains
-- only accepted stacks. Legacy loose copies and list spills leave the input.
local function name_set(names)
    if type(names) == 'string' then return {[names] = true} end
    local set = {}
    for key, value in pairs(names or {}) do
        if type(value) == 'string' then set[value] = true
        elseif value == true and type(key) == 'string' then set[key] = true end
    end
    return set
end

local function remove_forbidden(owner, ids, names)
    if not (owner and owner.valid) then return end
    local forbidden = name_set(names)
    if not next(forbidden) then return end
    for _, id in ipairs(ids) do
        local inv = owner.get_inventory(id)
        if inv then
            for _, item in ipairs(inv.get_contents()) do
                if forbidden[item.name] then inv.remove(item) end
            end
        end
    end
end
function remove_forbidden_items_from_player(player, names)
    if player and player.valid then
        remove_forbidden(player.character, {defines.inventory.character_main, defines.inventory.character_trash}, names)
    end
end
function remove_forbidden_items_from_spider(vehicle, names)
    remove_forbidden(vehicle, {defines.inventory.spider_trunk, defines.inventory.spider_trash}, names)
end

local function quality_name(quality)
    if not quality then return 'normal' end
    if type(quality) == 'string' then return quality end
    if quality.valid ~= false then return quality.name end
end
local function request(item)
    local count = item.count or 1
    local quality = quality_name(item.quality)
    if not (item.name and prototypes.item[item.name] and quality and prototypes.quality[quality])
        or type(count) ~= 'number' or count < 0 or count % 1 ~= 0 then return end
    return {name = item.name, count = count, quality = quality}
end
function check_container_for_items(container, items)
    if not (container and container.valid) then return false end
    -- Requests can contain the same ingredient on several lines. Do not
    -- spend the same stock twice or pay a normal cost with a defect.
    local available = {}
    for _, entry in ipairs(items) do
        local item = request(entry)
        if not item then return false end
        local name, quality = item.name, item.quality
        local amounts = available[name]
        if not amounts then amounts = {}; available[name] = amounts end
        local remaining = amounts[quality] or container.get_item_count{name = name, quality = quality}
        if remaining < item.count then return false end
        amounts[quality] = remaining - item.count
    end
    return true
end
function remove_items_from_container(container, items)
    if not (container and container.valid) then return 0 end
    local paid = 0
    for _, entry in ipairs(items) do
        local item = request(entry)
        if item and item.count > 0 then paid = paid + container.remove_item(item) end
    end
    return paid
end
function check_container_for_items_pay_part(container, items)
    if not (container and container.valid) then return false, 0 end
    -- Keep reverse payment priority but compact once. Two lines may share a
    -- template; reducing the unpaid balance must not change another request.
    local paid, old_size = 0, #items
    for i = old_size, 1, -1 do
        local item = request(items[i])
        if item then
            local count = item.count > 0 and container.remove_item(item) or 0
            paid = paid + count
            if count == item.count then items[i] = nil
            elseif count > 0 then
                local remaining = table.deepcopy(items[i])
                remaining.count = item.count - count
                items[i] = remaining
            end
        end
    end
    local kept = 0
    for i = 1, old_size do
        if items[i] then kept = kept + 1; items[kept] = items[i] end
    end
    for i = kept + 1, old_size do items[i] = nil end
    return kept == 0, paid
end
function clear_chest(chest, inventory_type)
    local inv = chest.get_inventory(inventory_type or defines.inventory.chest)
    if inv then inv.clear() end
end

function transfer_inventory_loose(source, dest, kind)
    if not (source and source.valid and dest and dest.valid) or source == dest then return 0 end
    local inv = source.get_inventory(kind)
    if not inv then return 0 end
    local copied = 0
    for i = 1, #inv do
        local stack = inv[i]
        if stack.valid_for_read then copied = copied + dest.insert(stack) end
    end
    return copied
end
function transfer_inventory(source, dest, kind, other_kind, filters)
    if not (source and source.valid and dest and dest.valid) then return 0 end
    local from, to = source.get_inventory(kind), dest.get_inventory(other_kind or kind)
    if not from or not to or from == to then return 0 end
    if not filters then return to.transfer_from_inventory(from) end
    local allowed, moved = name_set(filters), 0
    for i = 1, #from do
        local stack = from[i]
        if stack.valid_for_read and allowed[stack.name] then moved = moved + to.transfer_from_stack(stack) end
    end
    return moved
end

-- Only copy to newly placed equipment of the same prototype and quality.
-- If one slot cannot be reproduced, discard the copy, not the original.
local function copy_slots(from, to)
    if not from or from.is_empty() then return true end
    if not to or #to < #from then return false end
    for i = 1, #from do
        local stack = from[i]
        if stack.valid_for_read and not to[i].set_stack(stack) then return false end
    end
    return true
end
local function copy_energy(from, to)
    local burner = from.burner
    if burner then
        local target = to.burner
        if not target or not copy_slots(burner.inventory, target.inventory)
            or not copy_slots(burner.burnt_result_inventory, target.burnt_result_inventory) then return false end
        local burning = burner.currently_burning
        if burning then
            target.currently_burning = {name = burning.name.name, quality = burning.quality.name}
            target.remaining_burning_fuel = burner.remaining_burning_fuel
        end
        target.heat = burner.heat
    end
    if from.type == 'electric-energy-interface-equipment' then
        to.electric_buffer_size = from.electric_buffer_size
        to.power_production, to.power_usage = from.power_production, from.power_usage
    end
    if from.energy > 0 then to.energy = from.energy end
    if from.max_shield > 0 then to.shield = from.shield end
    return true
end
function transfer_quipment_grid_from_entities(source, dest)
    if not (source and source.valid and dest and dest.valid) then return 0 end
    local from, to = source.grid, dest.grid
    if not from or not to then return end
    if from == to then return 0 end
    local moved = 0
    for _, eq in ipairs(from.equipment) do
        local ghost = eq.type == 'equipment-ghost'
        local pos, shape = eq.position, eq.shape
        if pos.x + shape.width <= to.width and pos.y + shape.height <= to.height then
            local placed = to.put{name = ghost and eq.ghost_name or eq.name, quality = eq.quality.name, position = pos, ghost = ghost}
            if placed then
                local marked = eq.to_be_removed
                local ok, copied = true, true
                if not ghost then ok, copied = pcall(copy_energy, eq, placed) end
                -- Unlike take, order_removal takes a LuaEquipment directly.
                -- Retain the source until the destination also accepts its mark.
                if ok and copied and marked and not ghost then copied = to.order_removal(placed) end
                if ok and copied then from.take{equipment = eq} end
                if eq.valid then
                    if placed.valid then to.take{equipment = placed} end
                    if not ok then error(copied, 0) end
                else
                    moved = moved + 1
                end
            end
        end
    end
    return moved
end

-- Historical interface moves one fluid kind. Work storage by storage so two
-- inputs containing the same fluid at different temperatures keep their heat.
function transfer_fluid(source, dest)
    if not (source and source.valid and dest and dest.valid) then return nil, 0 end
    local name = next(source.get_fluid_contents())
    if not name or source == dest then return name, 0 end
    for existing in pairs(dest.get_fluid_contents()) do
        if existing ~= name then return name, 0 end
    end
    -- Insertion into a shared network can put the offered fluid straight back
    -- into the source. Never count that circulation as a transfer.
    local segments = {}
    if source.surface == dest.surface then
        for i = 1, dest.fluids_count do
            if dest.has_fluid_segment(i) then segments[dest.get_fluid_segment_id(i)] = true end
        end
    end
    local moved = 0
    for i = 1, source.fluids_count do
        local fluid = source.get_fluid(i)
        if fluid and fluid.name == name and fluid.amount > 0
            and not (source.has_fluid_segment(i) and segments[source.get_fluid_segment_id(i)]) then
            -- These native operations do not advance the simulation. The stock
            -- in the disjoint source is still present when we debit acceptance.
            local accepted = dest.insert_fluid(fluid)
            if accepted > 0 then
                source.remove_fluid(i, accepted)
                moved = moved + accepted
            end
            if accepted < fluid.amount then break end
        end
    end
    return name, moved
end

local function spill(surface, position, stack, loot, force)
    return surface.spill_item_stack{position = position, stack = stack, enable_looted = loot,
        force = force, allow_belts = false, use_start_position_on_failure = true}
end
function surface_spill_stack_list(surface, position, stacks, loot, force)
    for _, stack in pairs(stacks) do spill(surface, position, stack, loot, force) end
end
function spill_items_from_container(entity, kind)
    local inv = entity.get_inventory(kind)
    if not inv then return end
    local surface, position, force = entity.surface, entity.position, entity.force
    for i = 1, #inv do
        if inv[i].valid_for_read then spill(surface, position, inv[i], true, force) end
    end
end
function secure_destroy_spill_items(entity, kind)
    local inv = entity.get_inventory(kind)
    if not inv or inv.is_empty() then return entity.destroy() end
    local surface, position, force = entity.surface, entity.position, entity.force
    local saved = game.create_inventory(#inv)
    saved.transfer_from_inventory(inv)
    local destroyed = inv.is_empty() and entity.destroy()
    if not destroyed and inv.valid then inv.transfer_from_inventory(saved) end
    for i = 1, #saved do
        if saved[i].valid_for_read then spill(surface, position, saved[i], true, force) end
    end
    saved.destroy()
    return destroyed
end

local function refund(recipient, surface, position, stack)
    if not (stack.valid and stack.valid_for_read) then return end
    local count = stack.count
    local inserted = recipient and recipient.valid and recipient.insert(stack) or 0
    if inserted >= count then return end
    if inserted == 0 then spill(surface, position, stack, false); return end
    -- Event inventories are owned by the engine. A temporary copy keeps tags,
    -- freshness, durability and quality on the part that did not fit.
    local copy = game.create_inventory(1)
    copy[1].set_stack(stack)
    copy[1].count = count - inserted
    spill(surface, position, copy[1], false)
    copy.destroy()
end
function forbidden_construction_give_back_item(event, message, color)
    local entity = event.entity
    if not (entity and entity.valid) or entity.type == 'entity-ghost' or entity.type == 'tile-ghost' then return end
    local surface, position, force = entity.surface, entity.position, entity.force
    local site = event.name == defines.events.script_raised_built and entity.name == 'rsc-silo-stage2'
    local quality = entity.quality.name
    if not entity.destroy() then return end
    local recipient
    if site and prototypes.item['rsc-excavation-site'] then
        spill(surface, position, {name = 'rsc-excavation-site', count = 1, quality = quality}, false)
        recipient = force
    elseif event.platform and event.stack then
        local platform = event.platform
        refund(platform.valid and platform.hub, surface, position, event.stack)
        recipient = force
    elseif event.robot and event.stack then refund(nil, surface, position, event.stack)
    elseif event.consumed_items and event.player_index then
        recipient = game.get_player(event.player_index)
        local character = recipient and recipient.character
        -- A remote controller can build on a different surface from its body.
        local receiver = character and character.valid and character.surface == surface and recipient
        for i = 1, #event.consumed_items do refund(receiver, surface, position, event.consumed_items[i]) end
    end
    if message and recipient then mf_print(recipient, message, color or colors.lightred) end
end
