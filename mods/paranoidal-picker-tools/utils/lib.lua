--[Helper Functions]--
-- Currently mostly picker specific with plans to flesh out and add to appropriate places

local lib = {}

--- The player and its storage.players record, created when missing (the layout the kry_stdlib
--- Player module used: index, name, force).
function lib.get_player(player_index)
    local player = game.get_player(player_index)
    storage.players = storage.players or {}
    local pdata = storage.players[player.index]
    if not pdata then
        pdata = {index = player.index, name = player.name, force = player.force.name}
        storage.players[player.index] = pdata
    end
    return player, pdata
end

--- Area of a BoundingBox (named or array form).
local function box_size(box)
    local lt, rb = box.left_top or box[1], box.right_bottom or box[2]
    return math.abs((lt.x or lt[1]) - (rb.x or rb[1])) * math.abs((lt.y or lt[2]) - (rb.y or rb[2]))
end
lib.box_size = box_size

function lib.get_or_create_main_left_flow(player, flow_name)
    local main_flow = player.gui.left[flow_name .. '_main_flow']
    if not main_flow then
        main_flow =
            player.gui.left.add {
            type = 'flow',
            name = flow_name .. '_main_flow',
            direction = 'vertical',
            --style = 'vertical_flow_style'
        }
        main_flow.style.top_padding = 4
        main_flow.style.right_padding = 0
        main_flow.style.left_padding = 0
        main_flow.style.bottom_padding = 0
    end
    return main_flow
end

lib.ghosts = {
    ['entity-ghost'] = true,
    ['tile-ghost'] = true
}

--Return localised name, entity_prototype, and item_prototype
function lib.get_placeable_item(entity)
    local locname, ep
    if entity.name == 'entity-ghost' or entity.name == 'tile-ghost' then
        locname = entity.ghost_localised_name
        ep = entity.ghost_prototype
    else
        locname = entity.localised_name
        ep = entity.prototype
    end
    if ep and ep.mineable_properties and ep.mineable_properties.minable and ep.mineable_properties.products and ep.mineable_properties.products[1].type == 'item' then -- If the entity has mineable products.
        local ip = prototypes.item[ep.mineable_properties.products[1].name] -- Retrieve first available item prototype
        if ip and (ip.place_result or ip.place_as_tile_result) then -- If the entity has an item with a placeable prototype,
            return (ip.localised_name or locname), ep, ip
        end
        return locname, ep
    end
end

function lib.stack_is_ghost(stack, ghost)
    if ghost.name == 'entity-ghost' then
        return stack.prototype.place_result and stack.prototype.place_result.name == ghost.ghost_name
    elseif ghost.name == 'tile-ghost' then
        return stack.prototype.place_as_tile_result and stack.prototype.place_as_tile_result.result.name == ghost.ghost_name
    end
end

function lib.find_resources(entity)
    if entity.type == 'mining-drill' then
        local pos, radius = entity.position, prototypes.entity[entity.name].mining_drill_radius
        local area = {left_top = {x = pos.x - radius, y = pos.y - radius}, right_bottom = {x = pos.x + radius, y = pos.y + radius}}
        local name = entity.mining_target and entity.mining_target.name or nil
        return entity.surface.count_entities_filtered {area = area, type = 'resource', name = name}
    end
    return 0
end

function lib.get_item_stack(e, name, give_free)
    local stack = e.get_main_inventory().find_item_stack(name)
    if stack then
        return stack
    end
    if e.vehicle then
        local trunk = e.vehicle.get_inventory(defines.inventory.car_trunk)
        stack = trunk and trunk.find_item_stack(name)
        if stack then
            return stack
        end
    end
    if e.is_player() and (e.cheat_mode or give_free) then
        local inv = lib.create_buffer_corpse(e).get_inventory(defines.inventory.character_corpse)
        if inv[1].set_stack(name) then
            return inv[1]
        end
    end
end

function lib.create_buffer_corpse(player, inf)
    return player.surface.create_entity {
        name = 'picker-buffer-corpse-' .. (inf and 'inf' or 'instant'),
        position = {0, 0},
        force = player.force,
        inventory_size = 1,
        player_index = player.index
    }
end

-- Attempt to insert an item_stack or array of item_stacks into the entity
-- Spill to the ground at the entity/player anything that doesn't get inserted
-- @param entity: the entity or player object
-- @param item_stacks: a SimpleItemStack or array of SimpleItemStacks to insert
-- @return bool : there was some items inserted or spilled
--[[
function lib.insert_or_spill_items(entity, item_stacks)
    local new_stacks = {}
    if item_stacks then
        if item_stacks[1] and item_stacks[1].name then
            new_stacks = item_stacks
        elseif item_stacks and item_stacks.name then
            new_stacks = {item_stacks}
        end
        for _, stack in pairs(new_stacks) do
            local name, count, health = stack.name, stack.count, stack.health or 1
            if prototypes.item[name] and not prototypes.item[name].has_flag('hidden') and stack.count > 0 then
                local inserted = entity.insert {name = name, count = count, health = health}
                if inserted ~= count then
                    entity.surface.spill_item_stack(entity.position, {name = name, count = count - inserted, health = health}, true)
                end
            end
        end
        return new_stacks[1] and new_stacks[1].name and true
    end
end
]]--

-- most of this functionality was adapted from "Building Ghosts Inserts Modules" by protocol_1903
function lib.satisfy_requests(player, proxy)
    local entity

    if proxy.name == 'item-request-proxy' then
        entity = proxy.proxy_target
    else
        entity = proxy
        proxy = entity.item_request_proxy
    end

	-- do not continue processing if these values are invalid
	if not (proxy and entity) then return end

	local pinv = player.get_main_inventory()
	local minv = entity.get_module_inventory()

	-- do not continue processing if entity does not have module inventory
	if not (pinv and minv) then return end

	local new_requests = {}
	local changed = false
	-- InventoryPosition.stack is zero-based; count is the quantity still to insert.
	-- Transfer a real player stack: the engine enforces the slot's rules and moves
	-- the item (including its state) without a separate insert/remove transaction.
	local function deliver(entry, id)
		local outstanding = entry.count or 1
		if entry.inventory ~= minv.index or entry.stack >= #minv then return outstanding end
		local slot = minv[entry.stack + 1]
		local quality = id.quality or 'normal'
		if slot.valid_for_read and (slot.name ~= id.name or slot.quality.name ~= quality) then return outstanding end
		for i = 1, #pinv do
			local source = pinv[i]
			if source.valid_for_read and source.name == id.name and source.quality.name == quality then
				local before = source.count
				slot.transfer_stack(source, math.min(before, outstanding))
				local moved = before - (source.valid_for_read and source.count or 0)
				outstanding = outstanding - moved
				if outstanding == 0 then break end
			end
		end
		return outstanding
	end
	-- flying texts stack upwards: the first at the entity, each next 0.35 higher
	local text_x, text_y = entity.position.x, entity.position.y + 0.35
	local function pos()
		text_y = text_y - 0.35
		return {x = text_x, y = text_y}
	end

	for _, plan in ipairs(proxy.insert_plan or {}) do
		local id = plan.id
		local positions = plan.items.in_inventory or {}
		local inserted, remaining = 0, {}
		for _, entry in ipairs(positions) do
			local wanted = entry.count or 1
			local left = deliver(entry, id)
			inserted = inserted + wanted - left
			if left == wanted then
				remaining[#remaining + 1] = entry
			elseif left > 0 then
				remaining[#remaining + 1] = {inventory = entry.inventory, stack = entry.stack, count = left}
			end
		end
		if inserted > 0 then
			changed = true
			player.create_local_flying_text{
				text = {'', '-', inserted, ' ', prototypes.item[id.name].localised_name},
				position = pos(),
				color = {r = 1, g = 1, b = 1, a = 1}
			}
		end
		local grid_count = plan.items.grid_count
		if #remaining > 0 or (grid_count or 0) > 0 then
			new_requests[#new_requests + 1] = {id = id, items = {in_inventory = remaining, grid_count = grid_count}}
		end
	end
	if changed then
		if #new_requests == 0 and #(proxy.removal_plan or {}) == 0 then
			proxy.destroy()
		else
			proxy.insert_plan = new_requests
		end
	end
end

function lib.get_planner(player, planner, label)
    local found
    local inventory = player.get_main_inventory()
	player.clear_cursor()
	--game.print(serpent.line{player.cursor_stack})
    for i = 1, #inventory do
        local slot = inventory[i]
        if slot.valid_for_read then
            if slot.name == planner then
                if slot.is_blueprint then
                    if not slot.is_blueprint_setup() then
                        found = slot
                    elseif (label and slot.is_blueprint_setup() and slot.label and slot.label:find(label)) then
                        if player.cursor_stack.transfer_stack(slot) then
                            return player.cursor_stack
                        end
                    end
                elseif prototypes.item[planner] then
                    if player.cursor_stack.transfer_stack(slot) then

                        return player.cursor_stack
                    end
                end
            end
        end
    end
	if found and player.cursor_stack.transfer_stack(found) then
        return player.cursor_stack
    else
        return planner and prototypes.item[planner] and player.cursor_stack.set_stack(planner) and player.cursor_stack
    end
end

local function _matches_options(slot, options)
    local matches = false
    if options.is_blueprint_setup then
        matches = slot.is_blueprint and slot.is_blueprint_setup()
    end
    if options.is_blueprint_not_setup then
        matches = slot.is_blueprint and not slot.is_blueprint_setup()
    end
    if options.label then
        matches = slot.is_item_with_label and slot.label and slot.label:find(options.label)
    end
    if options.is_deconstruction_setup then
        matches = slot.is_deconstruction_item and (#slot.entity_filters > 0 or #slot.tile_filters > 0)
    end
    if options.is_deconstruction_not_setup then
        matches = slot.is_deconstruction_item and (#slot.entity_filters == 0 and #slot.tile_filters == 0)
    end
    return matches
end

-- Return the "inventory slot" where the item is found
-- accounts for quality if included, ignores quality otherwise
--function lib.find_item_in_inventory(item_name, inventory, options)
function lib.find_item_in_inventory(item_name, inventory, quality)
    options = options or {}
    local found

    for i = 1, #inventory, 1 do
        local slot = inventory[i]
        if slot.valid_for_read and slot.name == item_name and (not quality or slot.quality == quality) then
            found = slot
            break
        end
    end
    if found then
        return found
    end

end

function lib.set_or_swap_item(player, slot, item, set)
    if type(item) == "string" then
        return (set and slot.set_stack(item)) or (player.clear_cursor() and slot.set_stack(item))
    end
    return item and ((set and slot.set_stack(item)) or (player.clear_cursor() and slot.swap_stack(item) or slot.set_stack(item)))
end
--[[
function check_if_empty_planner(planner)

end
]]--
return lib
