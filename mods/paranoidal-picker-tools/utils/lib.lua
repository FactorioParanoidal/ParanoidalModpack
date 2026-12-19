-- Shared Picker helpers. Keep the legacy player record shape for old saves.
local lib = {}

function lib.get_player(index)
    local player = game.get_player(index)
    storage.players = storage.players or {}
    local data = storage.players[index]
    if not data then
        data = {index = index, name = player.name, force = player.force.name}
        storage.players[index] = data
    end
    return player, data
end

function lib.box_size(box)
    local a, b = box.left_top or box[1], box.right_bottom or box[2]
    return math.abs(((a.x or a[1]) - (b.x or b[1])) * ((a.y or a[2]) - (b.y or b[2])))
end

function lib.get_or_create_main_left_flow(player, flow_name)
    local parent, name = player.gui.left, flow_name .. '_main_flow'
    local flow = parent[name]
    if not flow then
        flow = parent.add {type = 'flow', name = name, direction = 'vertical'}
        flow.style.top_padding, flow.style.right_padding = 4, 0
        flow.style.left_padding, flow.style.bottom_padding = 4, 0
    end
    return flow
end

lib.ghosts = {['entity-ghost'] = true, ['tile-ghost'] = true}

function lib.get_placeable_item(entity)
    local ghost = lib.ghosts[entity.type]
    local prototype = ghost and entity.ghost_prototype or entity.prototype
    local label = ghost and entity.ghost_localised_name or entity.localised_name
    local choices = prototype.items_to_place_this
    for _, entry in ipairs(choices or {}) do
        local item = prototypes.item[entry.name]
        if item then return item.localised_name, prototype, item end
    end
    return label, prototype
end

function lib.stack_is_ghost(stack, ghost)
    if ghost.type == 'entity-ghost' then return stack.prototype.place_result == ghost.ghost_prototype end
    if ghost.type == 'tile-ghost' then
        local tile = stack.prototype.place_as_tile_result
        return tile and tile.result == ghost.ghost_prototype
    end
end

function lib.find_resources(entity)
    if entity.type ~= 'mining-drill' then return 0 end
    local p, r = entity.position, entity.prototype.mining_drill_radius
    local target = entity.mining_target
    return entity.surface.count_entities_filtered {
        area = {{p.x - r, p.y - r}, {p.x + r, p.y + r}}, type = 'resource', name = target and target.name,
    }
end

function lib.create_buffer_corpse(player, inf)
    return player.surface.create_entity {
        name = 'picker-buffer-corpse-' .. (inf and 'inf' or 'instant'), position = {0, 0},
        force = player.force, inventory_size = 1, player_index = player.index,
    }
end

function lib.get_item_stack(owner, name, give_free)
    local inventory = owner.get_main_inventory()
    local stack = inventory and inventory.find_item_stack(name)
    if stack then return stack end
    local vehicle = owner.vehicle
    if vehicle then
        local trunk_type = vehicle.type == 'spider-vehicle' and defines.inventory.spider_trunk or defines.inventory.car_trunk
        local trunk = vehicle.get_inventory(trunk_type)
        stack = trunk and trunk.find_item_stack(name)
        if stack then return stack end
    end
    if owner.is_player() and (owner.cheat_mode or give_free) then
        local corpse = lib.create_buffer_corpse(owner)
        local buffer = corpse and corpse.get_inventory(defines.inventory.character_corpse)
        if buffer and buffer[1].set_stack(name) then return buffer[1] end
    end
end

-- A request may name several slots and several qualities of one module. Build
-- the source index only when a request actually targets the module inventory.
local function module_sources(inventory)
    local by_name = {}
    for i = 1, #inventory do
        local stack = inventory[i]
        if stack.valid_for_read and stack.type == 'module' then
            local name, quality = stack.name, stack.quality.name
            local qualities = by_name[name]
            if not qualities then qualities = {}; by_name[name] = qualities end
            local list = qualities[quality]
            if not list then list = {first = 1}; qualities[quality] = list end
            list[#list + 1] = stack
        end
    end
    return by_name
end

local function deliver(slot, list, remaining)
    if not list then return remaining end
    for i = list.first, #list do
        local source = list[i]
        if source.valid_for_read then
            local before = source.count
            slot.transfer_stack(source, math.min(remaining, before))
            remaining = remaining - (before - (source.valid_for_read and source.count or 0))
        end
        if not source.valid_for_read and i == list.first then list.first = i + 1 end
        if remaining <= 0 then break end
    end
    return remaining
end

function lib.satisfy_requests(player, target)
    if not (player and player.valid and target and target.valid) then return end
    local proxy, entity
    if target.type == 'item-request-proxy' then
        proxy, entity = target, target.proxy_target
    else
        proxy, entity = target.item_request_proxy, target
    end
    if not (proxy and proxy.valid and entity and entity.valid) then return end
    local modules = entity.get_module_inventory()
    if not modules then return end
    local inventory = player.get_main_inventory()
    if not inventory then return end
    local pending, sources, messages = {}, nil, 0
    for _, plan in ipairs(proxy.insert_plan) do
        local id, items = plan.id, plan.items
        local inserted, positions, quality = 0, {}, id.quality or 'normal'
        for _, entry in ipairs(items.in_inventory or {}) do
            local wanted = entry.count or 1
            local left = wanted
            -- InventoryPosition.stack is zero-based, unlike LuaInventory.
            if wanted > 0 and entry.inventory == modules.index and entry.stack < #modules then
                local slot = modules[entry.stack + 1]
                if not slot.valid_for_read or (slot.name == id.name and slot.quality.name == quality) then
                    sources = sources or module_sources(inventory)
                    local available = sources[id.name]
                    left = deliver(slot, available and available[quality], wanted)
                end
            end
            inserted = inserted + wanted - left
            if left > 0 then
                if left ~= wanted then entry.count = left end
                positions[#positions + 1] = entry
            end
        end
        if inserted > 0 then
            local p = entity.position
            player.create_local_flying_text {
                text = {'', '-', inserted, ' ', prototypes.item[id.name].localised_name},
                position = {p.x, p.y - messages * 0.35}, color = {r = 1, g = 1, b = 1, a = 1},
            }
            messages = messages + 1
        end
        if #positions > 0 or (items.grid_count or 0) > 0 then
            items.in_inventory = positions
            pending[#pending + 1] = plan
        end
    end
    if messages == 0 then return end
    if #pending == 0 and #proxy.removal_plan == 0 then proxy.destroy() else proxy.insert_plan = pending end
end

function lib.get_planner(player, planner, label)
    if not (planner and prototypes.item[planner] and player.clear_cursor()) then return end
    local cursor, inventory = player.cursor_stack, player.get_main_inventory()
    if not cursor then return end
    local blank
    if inventory then
        for i = 1, #inventory do
            local slot = inventory[i]
            if slot.valid_for_read and slot.name == planner then
                if slot.is_blueprint and not slot.is_blueprint_setup() then
                    blank = slot
                elseif not slot.is_blueprint or (label and slot.label and slot.label:find(label)) then
                    if cursor.transfer_stack(slot) then return cursor end
                end
            end
        end
    end
    if blank and cursor.transfer_stack(blank) then return cursor end
    if not cursor.valid_for_read and cursor.set_stack {name = planner, count = 1} then return cursor end
end

function lib.find_item_in_inventory(item_name, inventory, quality)
    if quality then return inventory.find_item_stack {name = item_name, quality = quality} end
    for i = 1, #inventory do
        local slot = inventory[i]
        if slot.valid_for_read and slot.name == item_name then return slot end
    end
end

function lib.set_or_swap_item(player, slot, item, set)
    if not (slot and item) then return false end
    if set then return slot.set_stack(item) end
    if not player.clear_cursor() then return false end
    if type(item) == 'string' then return slot.set_stack(item) end
    return slot.swap_stack(item)
end

return lib
