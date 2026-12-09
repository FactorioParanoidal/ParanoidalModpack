local bounding_box = require("__flib__/bounding-box")

--- @param box BoundingBox
--- @return number
function bounding_box.area(box)
	return bounding_box.width(box) * bounding_box.height(box)
end

--- @alias ChestGroup
--- | { entities: LuaEntity[], bounding_box: BoundingBox, merged_chest_name: string }

--- @param event chest_merged_event
local function raise_on_chest_merged(event)
	script.raise_event(MergingChests.on_chest_merged_event_name, event)
end

--- @param entities LuaEntity[]
--- @return { [string]: { [boolean]: LuaEntity[] } }
local function group_by_name(entities)
	local groups = { }
	for _, entity in ipairs(entities) do
		local is_ghost = entity.name == 'entity-ghost'
		local entity_name = is_ghost and entity.ghost_name or entity.name
		groups[entity_name] = groups[entity_name] or {}
		groups[entity_name][is_ghost] = groups[entity_name][is_ghost] or {}
		table.insert(groups[entity_name][is_ghost], entity)
	end
	return groups
end

--- @alias Histogram
--- | number[]
--- | { min_index: integer, max_index: integer }

--- @param histogram Histogram
--- @param choose_size function
--- @return integer index, integer width, integer height
local function find_largest_rectangle_under_histogram(histogram, choose_size)
	local max_index = 0
	local max_width = 0
	local max_height = 0
	local max_exact = false

	local stack = { }
	local top = 0
	local index = 0

	local function calculate_area_and_update()
		local peak = stack[top]
		top = top - 1

		local width = histogram[peak + histogram.min_index]
		local height = top == 0 and index or (index - stack[top] - 1)

		if width == 0 or width * height < max_width * max_height then return end
		local w, h, exact = choose_size(width, height)
		if w and (w*h > max_width*max_height or w*h == max_width*max_height and exact and not max_exact) then
			max_index = index + histogram.min_index - height
			max_width, max_height, max_exact = w, h, exact
		end
	end

	while index < histogram.max_index - histogram.min_index + 1 do
		if top == 0 or histogram[stack[top] + histogram.min_index] <= histogram[index + histogram.min_index] then
			top = top + 1
			stack[top] = index
			index = index + 1
		else
			calculate_area_and_update()
		end
	end

	while top > 0 do
		calculate_area_and_update()
	end

	return max_index, max_width, max_height, max_exact
end

--- @param grid Grid
--- @param choose_size function
--- @return BoundingBox | nil
local function find_largest_rectangle(grid, choose_size, occupied_x)
	--- @type BoundingBox | nil
	local rectangle, best_area, best_exact = nil, 0, false

	--- @type Histogram
	local histogram = {
		min_index = grid.min_y,
		max_index = grid.max_y
	}
	local previous
	for col = 1, occupied_x and #occupied_x or (grid.max_x - grid.min_x + 1) do
		local x = occupied_x and occupied_x[col] or grid.min_x + col - 1
		local contiguous = previous and x == previous + 1
		previous = x
		local column = grid[x]
		for y = grid.min_y, grid.max_y do
			if column and column[y] then
				histogram[y] = ((contiguous and histogram[y]) or 0) + 1
			else
				histogram[y] = 0
			end
		end

		local y_start, width, height, exact = find_largest_rectangle_under_histogram(histogram, choose_size)
		local area = width * height
		if area > best_area or area == best_area and exact and not best_exact then
			best_area, best_exact = area, exact
			rectangle = {
				left_top = {
					x = x - width + 1,
					y = y_start
				},
				right_bottom = {
					x = x + 1,
					y = y_start + height
				}
			}
		end
	end

	return rectangle
end

--- @param entities LuaEntity[]
--- @param entity_name string
--- @param is_ghost boolean
--- @return ChestGroup[]
local function group_chests(entities, entity_name, is_ghost)
	local chest_grid = MergingChests.entities_to_grid(entities)

	-- An empty column breaks every rectangle. Keep signed x order and reset widths across gaps.
	local occupied_x
	if chest_grid.max_x - chest_grid.min_x + 1 > #entities * 2 then
		occupied_x = {}
		for x in pairs(chest_grid) do
			if type(x) == 'number' then occupied_x[#occupied_x + 1] = x end
		end
		table.sort(occupied_x)
	end
	-- The generated split-tool filters enumerate the actual, possibly non-monotone whitelist.
	-- Use it only when the full histogram rectangle does not exist. Keep old exact winners on ties.
	local shapes
	local function choose_size(w, h)
		if prototypes.entity[MergingChests.get_merged_chest_name(entity_name, w, h)] then return w, h, true end
		if not shapes then
			shapes = {}
			local tool = prototypes.item[MergingChests.merge_selection_tool_name]
			for _, proto in ipairs(tool.get_entity_filters(defines.selection_mode.alt_select) or {}) do
				local base, sw, sh = MergingChests.get_merged_chest_info(proto.name)
				if base == entity_name and proto.name == MergingChests.get_merged_chest_name(base, sw, sh) then
					shapes[#shapes+1] = {sw, sh, sw*sh}
				end
			end
			table.sort(shapes, function(a,b) return a[3] > b[3] or a[3] == b[3] and a[1] > b[1] end)
		end
		for _, size in ipairs(shapes) do
			if size[1] <= w and size[2] <= h then return size[1], size[2], false end
		end
	end
	local groups = { }
	local merged = false

	repeat
		merged = false

		local rectangle = find_largest_rectangle(chest_grid, choose_size, occupied_x)

		if rectangle and (bounding_box.width(rectangle) > 1 or bounding_box.height(rectangle) > 1) then
			--- @type ChestGroup
			local group = {
				entities = { },
				merged_chest_name = MergingChests.get_merged_chest_name(entity_name, bounding_box.width(rectangle), bounding_box.height(rectangle)),
				bounding_box = rectangle,
				is_ghost = is_ghost,
			}
			for x = rectangle.left_top.x, rectangle.right_bottom.x - 1 do
				for y = rectangle.left_top.y, rectangle.right_bottom.y - 1 do
					table.insert(group.entities, chest_grid[x][y])
					chest_grid[x][y] = nil
				end
			end

			table.insert(groups, group)
			merged = true
		end
	until not merged

	return groups
end

--- @param surface LuaSurface
--- @param force LuaForce
--- @param chest_name string
--- @param position MapPosition
--- @param is_ghost boolean
--- @param bar integer | nil Number of usable slots, `nil` when the chest should not have a bar
--- @param quality LuaQualityPrototype
--- @return LuaEntity?
local function create_merged_chest(surface, force, chest_name, position, is_ghost, bar, quality)
	local entity_data = {
		position = position,
		force = force,
		raise_built = true,
		quality = quality
	}
	if is_ghost then
		entity_data.name = 'entity-ghost'
		entity_data.inner_name = chest_name
		entity_data.bar = MergingChests.get_ghost_bar_value(chest_name, quality, bar)
	else
		entity_data.name = chest_name
	end
	local entity = surface.create_entity(entity_data)
	if entity and not is_ghost then
		MergingChests.apply_bar(entity, bar)
	end
	return entity
end

local function on_player_selected_area(event)
	if event.item and event.item == MergingChests.merge_selection_tool_name then
		local player = game.get_player(event.player_index)
		if not player then
			return
		end

		local entity_groups = group_by_name(event.entities)
		for entity_name, group in pairs(entity_groups) do
			for is_ghost, entities in pairs(group) do
				for _, chest_group_to_merge in ipairs(group_chests(entities, entity_name, is_ghost)) do
					local allow_loss = player.mod_settings[MergingChests.setting_names.allow_delete_items].value
					local layout
					if not is_ghost then layout = MergingChests.filtered_layout(chest_group_to_merge.entities, chest_group_to_merge.merged_chest_name, 1, allow_loss) end
					if layout == false then
						MergingChests.filter_refusal(player, chest_group_to_merge.entities[1].position)
					elseif is_ghost or layout or allow_loss or MergingChests.can_move_inventories(chest_group_to_merge.entities, chest_group_to_merge.merged_chest_name, bounding_box.area(chest_group_to_merge.bounding_box)) then
						local total_bar = MergingChests.get_total_bar(chest_group_to_merge.entities, is_ghost)
						local quality = MergingChests.get_minimum_quality(chest_group_to_merge.entities)
						local first_entity = chest_group_to_merge.entities[1]
						local original_position = first_entity.position

						local merged_chest = create_merged_chest(
							first_entity.surface,
							first_entity.force,
							chest_group_to_merge.merged_chest_name,
							bounding_box.center(chest_group_to_merge.bounding_box),
							is_ghost,
							total_bar,
							quality
						)
						if layout and (not merged_chest or not MergingChests.apply_filtered(layout, {merged_chest})) then
							MergingChests.discard_empty_replacements({merged_chest})
							MergingChests.filter_refusal(player, original_position)
						elseif merged_chest and merged_chest.valid then
							if not is_ghost then
								merged_chest.last_user = player
								if not layout then MergingChests.move_inventories(chest_group_to_merge.entities, { merged_chest }) end
							end
							MergingChests.reconnect_circuits(chest_group_to_merge.entities, { merged_chest })

							raise_on_chest_merged({
								player_index = event.player_index,
								surface = event.surface,
								merged_chest = merged_chest,
								split_chests = chest_group_to_merge.entities,
								is_ghost = is_ghost,
							})

							for _, entity in ipairs(chest_group_to_merge.entities) do
								entity.destroy({ raise_destroy = true })
							end
						end
					else
						player.create_local_flying_text({
							text = { 'flying-text.'..MergingChests.prefix_with_modname('items-would-be-deleted-merge') },
							position = chest_group_to_merge.entities[1].position
						})
					end
				end
			end
		end
	end
end

script.on_event(defines.events.on_player_selected_area, on_player_selected_area)
