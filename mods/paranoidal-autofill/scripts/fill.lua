-- Each compartment takes the first compatible rule entry that is already
-- satisfied or can be supplied from this player's inventory.
local compat = require('__paranoidal-autofill__/scripts/compat')
local M = {}

local function quality_name(value)
    if type(value) == 'table' then return value.name end
    return value or 'normal'
end

-- Only the last contributing stack needs an amount limit. Transfer real
-- stacks throughout: recreating items from name/count loses per-item state.
local function transfer_part(source, destination, amount)
    local before = source.count
    -- Merge before occupying empty slots; the engine checks the slot filter
    -- and the weapon's ammunition restrictions on each transfer.
    for pass = 1, 2 do
        for i = 1, #destination do
            local slot = destination[i]
            local filled = slot.valid_for_read
            if (pass == 1 and filled and slot.name == source.name and slot.quality == source.quality)
                or (pass == 2 and not filled) then
                local left = amount - (before - source.count)
                slot.transfer_stack(source, left)
                if before - source.count == amount then return amount end
            end
        end
    end
    return before - source.count
end

local function move(source, destination, id, first, index, want)
    if source == destination or not destination.can_insert(first) then return 0 end
    local moved = 0
    for i = index, #source do
        local stack = i == index and first or source[i]
        if stack.valid_for_read and stack.name == id.name and stack.quality.name == id.quality then
            local remaining, count = want - moved, stack.count
            if count > remaining then
                moved = moved + transfer_part(stack, destination, remaining)
            else
                moved = moved + destination.transfer_from_stack(stack)
            end
            if moved >= want then break end
        end
    end
    return moved
end

local function compartment_inventory(entity, comp)
    if comp.kind == 'fuel' then return entity.get_fuel_inventory() end
    return entity.get_inventory(comp.inventory)
end

local function top_up(comp, inventory, source, items, moved, missing)
    local first_missing, available
    for _, item in ipairs(items) do
        if compat.fits(comp, item.name) then
            local id = {name = item.name, quality = quality_name(item.quality)}
            if prototypes.quality[id.quality] then
                local short = item.count - inventory.get_item_count(id)
                if short <= 0 then return end
                local first, index = source.find_item_stack(id)
                if first then
                    available = true
                    local count = move(source, inventory, id, first, index, short)
                    if count > 0 then
                        id.count = count
                        moved[#moved + 1] = id
                        return
                    end
                elseif not first_missing then
                    first_missing = id
                end
            end
        end
    end
    if not available and first_missing then missing[#missing + 1] = first_missing end
end

function M.fill(entity, items, source)
    local info = compat.entity(entity.name)
    local moved, missing = {}, {}
    if not (info and source and source.valid) then return moved, missing end
    for _, comp in ipairs(info.compartments) do
        local inventory = compartment_inventory(entity, comp)
        if inventory and inventory.valid then top_up(comp, inventory, source, items, moved, missing) end
    end
    return moved, missing
end

return M
