local fh_util = require("fh_util")

-- Inventory IDs are contextual. The same number can address a different
-- inventory on a different prototype; never try trunk IDs on arbitrary entities.
local storage_inventories = {
    container = defines.inventory.chest, ["logistic-container"] = defines.inventory.chest,
    ["linked-container"] = defines.inventory.chest, ["infinity-container"] = defines.inventory.chest,
    car = defines.inventory.car_trunk, ["cargo-wagon"] = defines.inventory.cargo_wagon,
    ["spider-vehicle"] = defines.inventory.spider_trunk,
}
local function get_storage_inventory(entity)
    local id = storage_inventories[fh_util.get_effective_type(entity)]
    if not id then return end
    local inventory = entity.get_inventory(id)
    if inventory and inventory.valid and inventory.supports_filters() then return inventory end
    inventory = entity.get_output_inventory()
    if inventory and inventory.valid and inventory.supports_filters() then return inventory end
end

local function update_filter_slot(entity, slot, clicked_item)
    local effective_type = fh_util.get_effective_type(entity)
    local non_item = effective_type == "mining-drill" or effective_type == "asteroid-collector"
    local filter_to_set = non_item and clicked_item.name or clicked_item
    entity.set_filter(slot, filter_to_set)

    if effective_type == "inserter" and settings.global["fh-set-filter-on-inserter"].value then
        entity.use_filters = true
    end
end

local filtered_inventory_updater = {
    condition = function(entity)
        return get_storage_inventory(entity) ~= nil
    end,
    button_description = { "fh.tooltip-container-filters" },
    get_active_items = function(entity)
        local inventory = get_storage_inventory(entity)
        local active_items = {}
        if not inventory then return active_items end
        for i = 1, #inventory do
            local filter = inventory.get_filter(i)
            if fh_util.is_exact_item_filter(filter) then fh_util.add_item_to_table(active_items, filter) end
        end
        return active_items
    end,
    add = function(entity, clicked_item, modifiers)
        local inventory = get_storage_inventory(entity)
        if not inventory then return {"fh.filters-unavailable"} end
        if modifiers.shift or modifiers.control then
            local all = modifiers.control and modifiers.shift
            local refused, eligible = 0, 0
            for i = 1, #inventory do
                local apply = all
                if not apply and not inventory.get_filter(i) then
                    local stack = inventory[i]
                    if stack.valid_for_read then
                        apply = fh_util.is_same_item(stack, clicked_item)
                    else
                        apply = modifiers.control
                    end
                end
                if apply then
                    eligible = eligible + 1
                    if not inventory.set_filter(i, clicked_item) then refused = refused + 1 end
                end
            end
            if refused > 0 then return {"fh.filters-refused", refused} end
            if eligible == 0 then return {"fh.filters-no-match"} end
            return
        end
        local found_index
        for i = 1, #inventory do
            if not inventory.get_filter(i) then
                local stack = inventory[i]
                if stack.valid_for_read then
                    if fh_util.is_same_item(stack, clicked_item) then
                        found_index = i
                        break
                    end
                elseif not found_index then
                    found_index = i
                end
            end
        end
        if found_index then
            if not inventory.set_filter(found_index, clicked_item) then return {"fh.filters-refused", 1} end
            return
        end
        return { "fh.filters-full" }
    end,
    remove = function(entity, clicked_item, modifiers)
        local inventory = get_storage_inventory(entity)
        if not inventory then return {"fh.filters-unavailable"} end
        local found_index
        if modifiers.shift or modifiers.control then
            local refused = 0
            for i = 1, #inventory do
                if fh_util.is_exact_item_filter(inventory.get_filter(i), clicked_item) then
                    found_index = i
                    if not inventory.set_filter(i, nil) then refused = refused + 1 end
                end
            end
            if refused > 0 then return {"fh.filters-refused", refused} end
            if not found_index then return {"fh.filters-empty"} end
            return
        end
        for i = #inventory, 1, -1 do
            if fh_util.is_exact_item_filter(inventory.get_filter(i), clicked_item) then
                if not inventory[i].valid_for_read then
                    found_index = i
                    break
                elseif not found_index then
                    found_index = i
                end
            end
        end
        if found_index then
            if not inventory.set_filter(found_index, nil) then return {"fh.filters-refused", 1} end
            return
        end
        return { "fh.filters-empty" }
    end,
}

local function find_section(entity)
    local point = entity.get_logistic_point(defines.logistic_member_index.logistic_container)
    if not point or not point.valid then return end
    for _, section in ipairs(point.sections) do
        -- A group edit would silently change every other member of the group.
        if section.valid and section.is_manual and section.group == "" then
            return section
        end
    end
end

-- LogisticFilter.min is a whole int32 in raw slot units; the engine applies
-- the section's multiplier afterwards. Round up to the nearest whole unit.
local REQUEST_MAX = 2147483647
local function request_units(items, multiplier)
    return math.ceil(items / multiplier)
end

local function set_request(section, index, filter)
    if index > 65535 then return {"fh.requests-full"} end
    local conflict = section.set_slot(index, filter)
    if conflict then return {"gui-logistic-section.conflict-error", conflict} end
end

local logistic_chest_updater = {
    condition = function(entity)
        if fh_util.get_effective_type(entity) ~= "logistic-container" then
            return false
        end
        local logistic_mode = fh_util.get_effective_prototype(entity).logistic_mode
        return logistic_mode == "buffer" or logistic_mode == "requester"
    end,
    button_description = { "fh.tooltip-requests" },
    get_active_items = function(entity)
        local active_items = {}
        local found_section = find_section(entity)
        if not found_section then
            return active_items
        end
        for _, filter in pairs(found_section.filters) do
            local value = filter.value
            if (filter.min or 0) > 0 and fh_util.is_exact_item_filter(value) then
                fh_util.add_item_to_table(active_items, value)
            end
        end
        return active_items
    end,
    add = function(entity, clicked_item, modifiers)
        local found_section = find_section(entity)
        if not found_section then return {"fh.requests-no-section"} end
        local found_index, found_filter, vacant
        local filters = found_section.filters
        for index = 1, found_section.filters_count do
            local filter = filters[index]
            local value = filter and filter.value
            if fh_util.is_exact_item_filter(value, clicked_item) then
                found_index, found_filter = index, filter
                break
            elseif not value and not vacant then
                vacant = index
            end
        end
        local multiplier = found_section.multiplier
        if multiplier <= 0 then return { "fh.requests-zero-multiplier" } end
        local stack_size = prototypes.item[clicked_item.name].stack_size
        local found_count = (found_filter and found_filter.min) or 0
        local amount_to_set
        if modifiers.control then
            local slots = fh_util.get_effective_prototype(entity).get_inventory_size(defines.inventory.chest, entity.quality)
            if not slots or slots == 0 then return {"fh.filters-unavailable"} end
            amount_to_set = request_units(stack_size * slots, multiplier)
        else
            local delta = request_units(stack_size * (modifiers.shift and 5 or 1), multiplier)
            amount_to_set = found_count + delta
        end
        found_filter = found_filter or {}
        found_filter.value = found_filter.value or {type = "item", name = clicked_item.name, quality = clicked_item.quality, comparator = "="}
        local limit = math.min(found_filter.max or REQUEST_MAX, REQUEST_MAX)
        found_filter.min = math.min(amount_to_set, limit)
        if not found_index then
            found_index = vacant or found_section.filters_count + 1
            local capacity = fh_util.get_effective_prototype(entity).filter_count
            if capacity and found_index > capacity then return {"fh.requests-full"} end
        end
        local failure = set_request(found_section, found_index, found_filter)
        if failure then return failure end
        if amount_to_set > limit then return {"fh.requests-limited"} end
    end,
    remove = function(entity, clicked_item, modifiers)
        local found_section = find_section(entity)
        if not found_section then return {"fh.requests-no-section"} end
        local multiplier = found_section.multiplier
        if multiplier <= 0 and not modifiers.control then return { "fh.requests-zero-multiplier" } end
        local stack_size = prototypes.item[clicked_item.name].stack_size
        local amount_to_remove = not modifiers.control and request_units(stack_size * (modifiers.shift and 5 or 1), multiplier)
        for index, filter in pairs(found_section.filters) do
            local value = filter.value
            if fh_util.is_exact_item_filter(value, clicked_item) and (filter.min or 0) > 0 then
                local new_count = modifiers.control and 0 or math.max(0, filter.min - amount_to_remove)
                if new_count > 0 or filter.max ~= nil then
                    filter.min = new_count
                    return set_request(found_section, index, filter)
                end
                found_section.clear_slot(index)
                return
            end
        end
        return { "fh.requests-empty" }
    end,
}

local function is_non_item_slot(entity)
    local kind = fh_util.get_effective_type(entity)
    return kind == "mining-drill" or kind == "asteroid-collector"
end

local function slot_matcher(entity)
    return is_non_item_slot(entity) and fh_util.is_same_item or fh_util.is_exact_item_filter
end

local one_filter_updater = {
    condition = function(entity)
        return entity.filter_slot_count == 1 and fh_util.get_effective_type(entity) ~= "infinity-container"
    end,
    button_description = { "fh.tooltip-filters" },
    get_active_items = function(entity)
        local active_items = {}
        local filter = entity.get_filter(1)
        if is_non_item_slot(entity) or fh_util.is_exact_item_filter(filter) then fh_util.add_item_to_table(active_items, filter) end
        return active_items
    end,
    add = function(entity, clicked_item)
        local filter = entity.get_filter(1)
        if filter and not is_non_item_slot(entity) and not fh_util.is_exact_item_filter(filter) then
            return {"fh.filters-custom"}
        end
        update_filter_slot(entity, 1, clicked_item)
    end,
    remove = function(entity, clicked_item)
        local matches = slot_matcher(entity)
        if matches(entity.get_filter(1), clicked_item) then
            entity.set_filter(1, nil)
            return
        end
        return { "fh.filters-empty" }
    end,
}

local many_filters_updater = {
    condition = function(entity)
        return entity.filter_slot_count > 1 and fh_util.get_effective_type(entity) ~= "infinity-container"
    end,
    button_description = { "fh.tooltip-filters" },
    get_active_items = function(entity)
        local active_items = {}
        local non_item = is_non_item_slot(entity)
        for i = 1, entity.filter_slot_count do
            local filter = entity.get_filter(i)
            if non_item or fh_util.is_exact_item_filter(filter) then fh_util.add_item_to_table(active_items, filter) end
        end
        return active_items
    end,
    add = function(entity, clicked_item)
        local found_slot
        local matches = slot_matcher(entity)
        for i = 1, entity.filter_slot_count do
            local found_filter = entity.get_filter(i)
            if found_filter then
                if matches(found_filter, clicked_item) then
                    return
                end
            elseif not found_slot then
                found_slot = i
            end
        end
        if found_slot then
            update_filter_slot(entity, found_slot, clicked_item)
            return
        end
        return { "fh.filters-full" }
    end,
    remove = function(entity, clicked_item)
        local matches = slot_matcher(entity)
        for i = 1, entity.filter_slot_count do
            local filter = entity.get_filter(i)
            if matches(filter, clicked_item) then
                entity.set_filter(i, nil)
                return
            end
        end
        return { "fh.filters-empty" }
    end,
}

local splitter_filter_updater = {
    condition = function(entity)
        local effective_type = fh_util.get_effective_type(entity)
        return effective_type == "splitter" or effective_type == "lane-splitter"
    end,
    button_description = { "fh.tooltip-filters" },
    get_active_items = function(entity)
        local active_items = {}
        local filter = entity.splitter_filter
        if fh_util.is_exact_item_filter(filter) then fh_util.add_item_to_table(active_items, filter) end
        return active_items
    end,
    add = function(entity, clicked_item)
        local filter = entity.splitter_filter
        if filter and not fh_util.is_exact_item_filter(filter) then return {"fh.filters-custom"} end
        entity.splitter_filter = { name = clicked_item.name, quality = clicked_item.quality }
        if entity.splitter_output_priority == "none" then
            local outputs = entity.belt_neighbours.outputs
            if #outputs == 1 and outputs[1].valid then
                local vec_x = outputs[1].position.x - entity.position.x
                local vec_y = outputs[1].position.y - entity.position.y
                local on_right = (
                    (entity.direction == defines.direction.north and vec_x > 0) or
                    (entity.direction == defines.direction.south and vec_x < 0) or
                    (entity.direction == defines.direction.east and vec_y > 0) or
                    (entity.direction == defines.direction.west and vec_y < 0)
                )
                entity.splitter_output_priority = on_right and "left" or "right"
            else
                entity.splitter_output_priority = "left"
            end
        end
    end,
    remove = function(entity, clicked_item)
        if fh_util.is_exact_item_filter(entity.splitter_filter, clicked_item) then
            entity.splitter_filter = nil
            return
        end
        return { "fh.filters-empty" }
    end,
}

-- A logistic chest's primary control takes precedence over filterable slots.
local updaters = { logistic_chest_updater, splitter_filter_updater, many_filters_updater,
    one_filter_updater, filtered_inventory_updater }

return function(entity)
    if not (entity and entity.valid) then return end
    for _, updater in ipairs(updaters) do
        if updater.condition(entity) then
            return {
                get_active_items = function()
                    return updater.get_active_items(entity)
                end,
                add = function(clicked_item, modifiers)
                    return updater.add(entity, clicked_item, modifiers)
                end,
                remove = function(clicked_item, modifiers)
                    return updater.remove(entity, clicked_item, modifiers)
                end,
                button_description = updater.button_description
            }
        end
    end
end
