local enums = require("mpp.enums")
local mpp_util = require("mpp.mpp_util")
local compatibility = require("mpp.compatibility")

local floor, ceil = math.floor, math.ceil
local max = math.max
local table_insert = table.insert

local algorithm = {}

---@type table<string, Layout>
local layouts = {}
algorithm.layouts = layouts
local function require_layout(layout)
	layouts[layout] = require("layouts."..layout)
	layouts[#layouts+1] = layouts[layout]
end
require_layout("simple")
require_layout("compact")
require_layout("super_compact")
require_layout("sparse")
require_layout("pipe")
require_layout("logistics")
require_layout("compact_logistics")
require_layout("sparse_logistics")
require_layout("blueprints")

---@alias TaskType
---| "layout"
---| "belt_planner"

---@class TaskState
---@field type TaskType
---@field direction_choice string
---@field player LuaPlayer
---@field player_index uint32? Owner index, available even after the LuaPlayer becomes invalid
---@field force LuaForce? Captured before any deferred placement
---@field surface LuaSurface
---@field coords Coords

---@class MinimumPreservedState : TaskState
---@field layout_choice string
---@field resources LuaEntity[] Filtered resources
---@field belts BaseBeltSpecification[]
---@field belt_planner_belts BeltPlannerSpecification
---@field belt_choice string
---@field _previous_state MinimumPreservedState?
---@field _collected_ghosts LuaEntity[]
---@field _preview_rectangle? LuaRenderObject LuaRendering.draw_rectangle
---@field _lane_info_rendering LuaRenderObject[]
---@field _render_objects List<LuaRenderObject> LuaRendering objects

---@class State : MinimumPreservedState
---@field _callback string -- callback to be used in the tick
---@field tick number
---@field is_space boolean
---@field resource_tiles GridTile
---@field found_resources LuaEntity[] Resource name -> resource category mapping
---@field resource_counts {name: string, count: number}[] Highest count resource first
---@field requires_fluid boolean
---@field mod_version string
---@field performance_scaling number
---
---@field layout_choice string
---@field direction_choice string
---@field miner_choice string
---@field miner_quality_choice string
---@field pole_choice string
---@field pole_quality_choice string
---@field belt_choice string Belt name
---@field belt_quality_choice string
---@field space_belt_choice string
---@field space_belt_quality_choice string
---@field lamp_choice boolean Lamp placement
---@field coverage_choice boolean
---@field logistics_choice string
---@field logistics_quality_choice string
---@field landfill_choice boolean
---@field space_landfill_choice string
---@field avoid_water_choice boolean
---@field avoid_cliffs_choice boolean
---@field start_choice boolean
---@field deconstruction_choice boolean
---@field pipe_choice string
---@field pipe_quality_choice string
---@field module_choice string
---@field module_quality_choice string
---@field force_pipe_placement_choice boolean
---@field print_placement_info_choice boolean
---@field display_lane_filling_choice boolean
---@field ore_filtering_choice boolean
---@field ore_filtering_selected string?
---@field belt_planner_choice boolean
---@field belt_merge_choice boolean
---@field balancer_choice boolean
---
---@field grid Grid
---@field convolution_cache GridTile[]
---@field deconstruct_specification DeconstructSpecification
---@field miner MinerStruct
---@field pole PoleStruct
---@field belt BeltStruct
---@field blueprint_choice LuaGuiElement
---@field blueprint_inventory LuaInventory
---@field blueprint LuaItemStack
---@field cache EvaluatedBlueprint

--- Return value for layout callbacks
--- string	- name of next callback
--- true	- repeat the current callback
--- false	- job is finished
---@alias CallbackState string|boolean

local function selected_blueprint(data)
	local item = data.choices.blueprint_choice
	if not (item and item.valid and item.valid_for_read and item.is_blueprint) then return end
	local cached = data.blueprints.cache[item.item_number]
	if cached and cached:check_valid() then return cached end
end

---@param event EventData.on_player_selected_area
---@return State|nil
---@return LocalisedString error status
local function create_state(event)
	---@diagnostic disable-next-line: missing-fields
	local state = {} --[[@as State]]
	state.type = "layout"
	state._callback = "start"
	state.tick = 0
	state.mod_version = script.active_mods["mining-patch-planner"]
	state._preview_rectangle = nil
	state._collected_ghosts = {}
	state._render_objects = List()
	state._lane_info_rendering = {}
	state.performance_scaling = max(0.01, settings.global["mpp-performance-scaling"].value --[[@as number]])

	---@type PlayerData
	local player_data = storage.players[event.player_index]

	-- game state properties
	state.surface = event.surface
	state.is_space = compatibility.is_space(event.surface.index)
	state.player = game.get_player(event.player_index)
	state.player_index = event.player_index
	state.force = state.player.force

	-- fill in player option properties
	local player_choices = player_data.choices
	for k, v in pairs(player_choices) do
		state[k] = util.copy(v)
	end

	if state.is_space then
		if prototypes.entity["se-space-pipe"] then
			state.pipe_choice = "se-space-pipe"
		else
			state.pipe_choice = "none"
		end

		state.belt_choice = state.space_belt_choice
		state.belt_quality_choice = state.space_belt_quality_choice
	end

	state.debug_dump = mpp_util.get_dump_state(event.player_index)

	if state.layout_choice == "blueprints" then
		state.cache = selected_blueprint(player_data)
		if not state.cache then return nil, {"mpp.msg_unselected_blueprint"} end
		state.miner_choice = state.cache.miner_name
		state.miner_quality_choice = state.cache.miner_quality or "normal"
		state.blueprint_choice = nil -- a queued plan uses its metadata, not a removable inventory slot
	end

	return state
end

---Filters resource entity list and returns patch coordinates and size
---@param entities LuaEntity[]
---@param available_resource_categories table<string, true>
---@return Coords @bounds of found resources
---@return LuaEntity[] @Filtered entities
---@return table<string, string> @key:resource name; value:resource category
---@return {name: string, count: number}[] @resource counts table
local function process_entities(entities, available_resource_categories)
	local filtered, found_resources, counts = List(), {}, {}
	local x1, y1 = math.huge, math.huge
	local x2, y2 = -math.huge, -math.huge
	local _, cached_resource_categories, solid_resources = enums.get_available_miners()
	for _, entity in pairs(entities) do
		if not entity.valid then goto continue end
		local name, proto = entity.name, entity.prototype
		local category = proto.resource_category

		found_resources[name] = category
		if solid_resources[name] and cached_resource_categories[category] and available_resource_categories[category] then
			counts[name] = 1 + (counts[name] or 0)
			filtered:push(entity)
			local position = entity.position
			local x, y = position.x, position.y
			if x < x1 then x1 = x end
			if y < y1 then y1 = y end
			if x2 < x then x2 = x end
			if y2 < y then y2 = y end
		end
		::continue::
	end

	local resource_counts = {}
	for k, v in pairs(counts) do table.insert(resource_counts, {name=k, count=v}) end
	table.sort(resource_counts, function(a, b)
		return a.count > b.count or (a.count == b.count and a.name < b.name)
	end)

	local coords = {
		x1 = x1, y1 = y1, x2 = x2, y2 = y2,
		ix1 = floor(x1), iy1 = floor(y1),
		ix2 = ceil(x2), iy2 = ceil(y2),
		gx = x1 - 1, gy = y1 - 1,
	}
	coords.w, coords.h = coords.ix2 - coords.ix1, coords.iy2 - coords.iy1
	return coords, filtered, found_resources, resource_counts
end

---@param player_data PlayerData
---@return table<string, true>
local function get_miner_categories(player_data)
	if player_data.choices.layout_choice == "blueprints" then
		local bp = selected_blueprint(player_data)
		return bp and bp:get_resource_categories() or {}
	else
		local proto = prototypes.entity[player_data.choices.miner_choice]
		return proto and proto.resource_categories or {}
	end
end

---@param resources LuaEntity[]
---@param cache table<number, table<number, true>>
---@return LuaEntity[]
local function find_new_resources(resources, cache)
	local new = {}
	for _, resource in pairs(resources) do
		if resource.valid then
			local pos = resource.position
			local x, y = floor(pos.x), floor(pos.y)
			local row = cache[y]
			if not row then row = {}; cache[y] = row end
			local previous = row[x]
			-- A depleted resource may have been replaced at the same coordinates.
			if not previous or (previous ~= true and not previous.valid) then
				row[x] = resource
				table_insert(new, resource)
			end
		end
	end
	return new
end

--- Algorithm hook
--- Returns nil if it fails
---@param event EventData.on_player_selected_area
function algorithm.on_player_selected_area(event)
	local player = game.get_player(event.player_index)
	---@type PlayerData
	local player_data = storage.players[event.player_index]
	local state, err = create_state(event)
	if not state then return nil, err end
	local layout = layouts[player_data.choices.layout_choice]

	if not layout or state.miner_choice == "none" or not prototypes.entity[state.miner_choice] then
		return nil, {"mpp.msg_miner_err_3"}
	end

	local direction = state.direction_choice
	if player_data.selection_surface ~= event.surface then
		algorithm.clear_selection(player_data)
	end
	local collected_resources = player_data.selection_collection

	local new = find_new_resources(event.entities, player_data.selection_cache)

	for _, resource in pairs(new) do
		table_insert(collected_resources, resource)
	end
	algorithm.clear_selection(player_data)

	local layout_categories = state.cache and state.cache:get_resource_categories() or get_miner_categories(player_data)
	local coords, filtered, found_resources, resource_counts = process_entities(collected_resources, layout_categories)
	state.coords = coords
	coords.is_horizontal = direction == "east" or direction == "west"
	coords.is_vertical = not coords.is_horizontal
	state.resources = filtered
	state.found_resources = found_resources
	state.requires_fluid = false
	state.resource_counts = resource_counts

	if #state.resources == 0 then
		for resource, category in pairs(state.found_resources) do
			if not layout_categories[category] then
				local miner_name = prototypes.entity[state.miner_choice].localised_name
				local resource_name = prototypes.entity[resource].localised_name
				return nil, {"", {"mpp.msg_miner_err_2_1"}, " \"", miner_name, "\" ", {"mpp.msg_miner_err_2_2"}, " \"", resource_name, "\""}
			end
		end

		return nil, {"mpp.msg_miner_err_0"}
	end

	if state.ore_filtering_choice then -- determine filtered ore
		-- A final single-ore pass can select the desired ore from a larger
		-- accumulated patch, but never select a resource this drill cannot mine.
		local eligible = {}
		for _, resource in ipairs(resource_counts) do eligible[resource.name] = true end
		local selected
		for _, ent in pairs(event.entities) do
			if ent.valid and eligible[ent.name] then
				if selected and ent.name ~= selected then selected = nil; break end
				selected = ent.name
			end
		end
		state.ore_filtering_selected = selected or resource_counts[1].name
	end

	if state.ore_filtering_selected then
		local proto = prototypes.entity[state.ore_filtering_selected]
		state.requires_fluid = not not proto.mineable_properties.required_fluid
	else
		for _, t in pairs(resource_counts) do
			local proto = prototypes.entity[t.name]
			if proto.mineable_properties.required_fluid then
				state.requires_fluid = true
				break
			end
		end
	end

	if state.requires_fluid and not player.force.mining_with_fluid then
		return nil, {"cant-build-reason.mining-with-fluid-not-available"}
	end

	local valid, reason = layout:validate(state)
	if not valid then return nil, reason end
	layout:initialize(state)

	local last_state = player_data.last_state --[[@as MinimumPreservedState]]
	if last_state ~= nil then
		local renderables = last_state._render_objects or {}

		local same = mpp_util.coords_overlap(coords, last_state.coords) and last_state.surface == event.surface

		if same and (not last_state.force or last_state.force == state.force) then
			for _, renderObject in ipairs(renderables) do
				if renderObject.valid then renderObject.destroy() end
			end
			state._previous_state = last_state
		else
			-- This is an undo fallback, never a request to deconstruct a different patch.
			state._undo_fallback = last_state
			local ttl = mpp_util.get_display_duration(event.player_index)
			for _, renderObject in ipairs(renderables) do
				if renderObject.valid then
					if ttl > 0 then renderObject.time_to_live = ttl else renderObject.destroy() end
				end
			end
		end
		player_data.last_state = nil
		mpp_util.update_undo_button(player_data)
	end

	local c = state.coords
	state._preview_rectangle = rendering.draw_rectangle{
		surface=state.surface,
		left_top={c.ix1, c.iy1}, right_bottom={c.ix2, c.iy2},
		filled=false, color={0, 0.8, 0.3, 1}, width=8,
		draw_on_ground=true, players={state.player},
	}
	return state
end

function algorithm.on_player_alt_selected_area(event)
	---@type PlayerData
	local player_data = storage.players[event.player_index]
	if player_data.selection_surface ~= event.surface then
		algorithm.clear_selection(player_data)
		player_data.selection_surface = event.surface
	end

	local selection_collection = player_data.selection_collection
	local selection_render = player_data.selection_render

	local layout_categories = get_miner_categories(player_data)

	local _, filtered = process_entities(event.entities, layout_categories)

	local new = find_new_resources(filtered, player_data.selection_cache)

	for _, resource in pairs(new) do
		local pos = resource.position
		local square = rendering.draw_rectangle{
			left_top = {pos.x-.5, pos.y-.5},
			right_bottom = {pos.x+.5, pos.y+.5},
			color = {0, 0, 0.3, .3},
			players = {event.player_index},
			surface = event.surface,
			filled = true,
			draw_on_ground = true,
		}
		table_insert(selection_render, square)
		table_insert(selection_collection, resource)
	end

end

---Sets renderables timeout
---@param player_data PlayerData
function algorithm.on_gui_open(player_data)
	local last_state = player_data.last_state
	if last_state == nil or last_state._render_objects == nil then return end

	local ttl = mpp_util.get_display_duration(last_state.player.index)
	if ttl > 0 then
		for _, renderObject in ipairs(last_state._render_objects) do
			if renderObject.valid then
				renderObject.time_to_live = 0
			end
		end
	end
end

---Sets renderables timeout
---@param player_data PlayerData
function algorithm.on_gui_close(player_data)
	local last_state = player_data.last_state
	if last_state == nil or last_state._render_objects == nil then return end

	local ttl = mpp_util.get_display_duration(last_state.player.index)
	if ttl > 0 then
		for _, renderObject in ipairs(last_state._render_objects) do
			if renderObject.valid then
				renderObject.time_to_live = ttl
			end
		end
	else
		for _, renderObject in ipairs(last_state._render_objects) do
			if renderObject.valid then
				renderObject.destroy()
			end
		end
	end
end

---@param player_data PlayerData
function algorithm.cleanup_last_state(player_data)
	local state = player_data.last_state
	if not state then return end

	local ply = state.player
	if not ply.valid or not state.surface.valid then return end
	local force = state.force or ply.force
	if not force.valid or force ~= ply.force then return end
	-- Retire the entry before nested deconstruction events can issue a second undo.
	player_data.last_state = nil
	mpp_util.update_undo_button(player_data)
	if type(state._collected_ghosts) == "table" then
		for _, ghost in pairs(state._collected_ghosts) do
			if not ply.valid or not force.valid or not state.surface.valid or ply.force ~= force then break end
			if ghost.valid and ghost.force == force and ghost.surface == state.surface
				and (ghost.type == "entity-ghost" or ghost.type == "tile-ghost") then
				ghost.order_deconstruction(force, ply)
			end
		end
		state._collected_ghosts = {}
	end

	if type(state._render_objects) == "table" then
		for _, renderObject in ipairs(state._render_objects) do
			if renderObject.valid then
				renderObject.destroy()
			end
		end
		state._render_objects = List()
	end

	if state._preview_rectangle and state._preview_rectangle.valid then
		state._preview_rectangle.destroy()
	end
end

---@param player_data PlayerData
function algorithm.clear_selection(player_data)
	for k, renderObject in pairs(player_data.selection_render or {}) do
		-- rendering.destroy(v)
		if renderObject.valid then
			renderObject.destroy()
		end
	end
	player_data.selection_surface = nil
	player_data.selection_render = {}
	player_data.selection_collection = {}
	player_data.selection_cache = {}
end

return algorithm
