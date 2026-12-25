require("mpp.global_extends")
local conf = require("configuration")
local compatibility = require("mpp.compatibility")
require("migration")
algorithm = require("algorithm")
local gui = require("gui.gui")
local grid_meta = require("mpp.grid_mt")
local bp_meta = require("mpp.blueprintmeta")
local render_util = require("mpp.render_util")
local mpp_util = require("mpp.mpp_util")
local task_runner = require("mpp.task_runner")
local belt_planner = require("mpp.belt_planner")
local coord_convert = mpp_util.coord_convert
local EAST, NORTH, SOUTH, WEST, ROTATION = mpp_util.directions()
local floor = math.floor

---@class MppStorage
---@field players table<number, PlayerData>
---@field tasks State[]
---@field immediate_tasks TaskState[]
---@field version number

storage = storage --[[@as MppStorage]]

script.on_init(conf.initialize_storage)

-- A change of owner or a cleared surface invalidates previews and pending
-- plans, not buildings or ghosts which have already been placed.
local function discard_plans(data, surface)
	if not surface or data.selection_surface == surface then algorithm.clear_selection(data) end
	local last = data.last_state
	if last and (not surface or last.surface == surface) then
		for _, obj in pairs(last._render_objects or {}) do
			if obj.valid then obj.destroy() end
		end
		data.last_state = nil
		mpp_util.update_undo_button(data)
	end
	belt_planner.clear_belt_planner_stack(data, surface)
end

script.on_event(defines.events.on_player_removed, function(event)
	local index = event.player_index
	task_runner.remove_player_tasks(index)
	local data = storage.players[index]
	if data then discard_plans(data) end
	conf.remove_player(index)
end)

script.on_event(defines.events.on_player_changed_force, function(event)
	local index = event.player_index
	task_runner.remove_player_tasks(index)
	local data = storage.players[index]
	if not data then return end
	discard_plans(data)
	conf.update_player_quality_data(index)
	gui.update_quality_sections(data)
end)

script.on_event({defines.events.on_pre_surface_deleted, defines.events.on_pre_surface_cleared}, function(event)
	local surface = game.get_surface(event.surface_index)
	if not surface then return end
	task_runner.remove_player_tasks(nil, surface)
	for _, data in pairs(storage.players) do discard_plans(data, surface) end
end)

---@param event EventData
function task_runner_handler(event)
	storage.immediate_tasks = storage.immediate_tasks or {}
	storage.tasks = storage.tasks or {}
	-- Leave even the active job visible to nested removal/force/surface events.
	-- A still-live route owns the head until its last placement slice.
	local task = storage.immediate_tasks[1]
	if task then
		local more
		if not __DebugAdapter then
			more = task_runner.belt_plan_task(task)
		else
			local ok, result = pcall(task_runner.belt_plan_task, task)
			if ok then more = result else game.print(result) end
		end
		if storage.immediate_tasks[1] == task and not more then table.remove(storage.immediate_tasks, 1) end
	end
	
	if #storage.tasks > 0 then
		local layout_task = storage.tasks[1]
		task_runner.mining_patch_task(layout_task)
	end
	
	if #storage.tasks == 0 and #storage.immediate_tasks == 0 then
		return script.on_event(defines.events.on_tick, nil)
	end
end

script.on_event(defines.events.on_player_selected_area, function(event)
	---@cast event EventData.on_player_selected_area
	if event.item ~= "mining-patch-planner" then return end
	local player = game.get_player(event.player_index)
	if not player then return end

	if #event.entities == 0 then
		if __DebugAdapter then
			---@type PlayerData?
			local player_data = storage.players[event.player_index]
			if player_data == nil or player_data.last_state == nil then return end
			local last_state = player_data.last_state --[[@as MinimumPreservedState]]
			local coords = last_state.coords
			event = {
				surface = last_state.surface,
				entities = last_state.surface.find_entities_filtered{
					area = {{coords.ix1, coords.iy1}, {coords.ix2, coords.iy2}},
					type  = "resource",
				},
				player_index = event.player_index,
			}
		else
			return
		end
	end

	for _, task in ipairs(storage.tasks) do
		if task.player == player then
			return
		end
	end

	local state, error = algorithm.on_player_selected_area(event)
	if state then
		table.insert(storage.tasks, state)
		script.on_event(defines.events.on_tick, task_runner_handler)
	elseif error then
		player.print(error)
	end
end)

script.on_event(defines.events.on_player_alt_selected_area, function(event)
	---@cast event EventData.on_player_alt_selected_area
	local player = game.get_player(event.player_index)
	if not player then return end
	local cursor_stack = player.cursor_stack
	if not cursor_stack or not cursor_stack.valid or not cursor_stack.valid_for_read then return end
	if cursor_stack.name ~= "mining-patch-planner" then return end

	if not __DebugAdapter then
		algorithm.on_player_alt_selected_area(event)
	else
		local success
		success, err = pcall(algorithm.on_player_alt_selected_area, event)
		if success == false then
			game.print(err)
		end
	end
end)

script.on_event(defines.events.on_player_alt_reverse_selected_area, function(event)
	---@cast event EventData.on_player_alt_reverse_selected_area
	if not __DebugAdapter then return end

	local player = game.get_player(event.player_index)
	if not player then return end
	local cursor_stack = player.cursor_stack
	if not cursor_stack or not cursor_stack.valid or not cursor_stack.valid_for_read then return end
	if cursor_stack and cursor_stack.valid and cursor_stack.valid_for_read and cursor_stack.name ~= "mining-patch-planner" then return end

	---@type PlayerData
	local player_data = storage.players[event.player_index]

	local debugging_choice = player_data.choices.debugging_choice
	debugging_func = render_util[debugging_choice]

	if debugging_func then

		local res, error = pcall(
			debugging_func,
			player_data, event
		)

		if res == false then
			game.print(error)
		end
	else
		game.print("Не выбрана допустимая функция отладки")
	end

end)

script.on_event(defines.events.on_player_reverse_selected_area, function(event)
	if not __DebugAdapter then return end

	local player = game.get_player(event.player_index)
	if not player then return end
	local cursor_stack = player.cursor_stack
	if not cursor_stack or not cursor_stack.valid or not cursor_stack.valid_for_read then return end
	if cursor_stack and cursor_stack.valid and cursor_stack.valid_for_read and cursor_stack.name ~= "mining-patch-planner" then return end

	rendering.clear("mining-patch-planner")
end)

script.on_load(function()
	if storage.players then
		for _, ply in pairs(storage.players) do
			---@cast ply PlayerData
			if ply.blueprints and ply.blueprints.cache then
				for _, bp in pairs(ply.blueprints.cache) do
					setmetatable(bp, bp_meta)
				end
			end
			if ply.last_state then
				if ply.last_state.grid then
					setmetatable(ply.last_state.grid, grid_meta)
				end
			end
		end
	end

	local tasks, immediate = storage.tasks, storage.immediate_tasks
	if (tasks and #tasks > 0) or (immediate and #immediate > 0) then
		script.on_event(defines.events.on_tick, task_runner_handler)
	end
	if tasks then
		for _, task in ipairs(tasks) do
			-- A blueprint can leave the selection cache while its layout is queued.
			if task.layout_choice == "blueprints" and task.cache then setmetatable(task.cache, bp_meta) end
			---@type Layout
			local layout = algorithm.layouts[task.layout_choice]
			if layout then layout:on_load(task) end
		end
	end
end)

local function cursor_stack_check(e)
	---@cast e EventData.on_player_cursor_stack_changed
	local player = game.get_player(e.player_index)
	if not player then return end
	---@type PlayerData
	local player_data = storage.players[e.player_index]
	if not player_data then return end
	local frame = player.gui.screen["mpp_settings_frame"]
	if player_data.blueprint_add_mode and frame and frame.visible then
		return
	end

	local cursor_stack = player.cursor_stack
	if (cursor_stack and
		cursor_stack.valid and
		cursor_stack.valid_for_read and
		cursor_stack.name == "mining-patch-planner"
	) then
		if e.tick < (player_data.tick_expires or 0) then player_data.tick_expires = math.huge end
		gui.show_interface(player)
		algorithm.on_gui_open(player_data)
	else
		-- Unrelated cursor changes must not extend an already closed plan.
		local closing = frame and frame.visible
		if player_data.tick_expires == math.huge then
			player_data.tick_expires = e.tick + mpp_util.get_display_duration(e.player_index)
		end
		gui.hide_interface(player)
		if closing then algorithm.on_gui_close(player_data) end
		algorithm.clear_selection(player_data)
	end
end

script.on_event(defines.events.on_player_cursor_stack_changed, cursor_stack_check)

script.on_event(defines.events.on_surface_deleted, compatibility.on_surface_deleted)

script.on_event(defines.events.on_player_changed_surface, function(event)
	local player_data = storage.players[event.player_index]
	if player_data then algorithm.clear_selection(player_data) end
	cursor_stack_check(event)
end)

local function refresh_force_quality(force)
	if not script.feature_flags.quality then return end
	for _, player in pairs(force.players) do
		local data = storage.players[player.index]
		if data then
			conf.update_player_quality_data(player.index)
			gui.update_quality_sections(data)
		end
	end
end

script.on_event(defines.events.on_research_reversed, function(event)
	for _, effect in pairs(event.research.prototype.effects or {}) do
		if effect.type == "unlock-quality" then return refresh_force_quality(event.research.force) end
	end
end)
script.on_event(defines.events.on_force_reset, function(event) refresh_force_quality(event.force) end)
script.on_event(defines.events.on_forces_merged, function(event) refresh_force_quality(event.destination) end)

script.on_event(defines.events.on_research_finished, function(event)
	---@cast event EventData.on_research_finished
	local effects = event.research.prototype.effects or {}
	local qualities_to_unhide = List()
	for _, effect in pairs(effects) do
		---@cast effect TechnologyModifier
		if effect.type == "unlock-quality" then
			local quality = effect.quality
			qualities_to_unhide:push(type(quality) == "string" and quality or quality.name)
		end
	end
	
	if #qualities_to_unhide == 0 then return end
	
	conf.unhide_qualities_for_force(event.research.force, qualities_to_unhide)
	for _, player in pairs(event.research.force.players) do
		local data = storage.players[player.index]
		if data then gui.update_quality_sections(data) end
	end
end)

do
	local events = compatibility.get_se_events()
	for k, v in pairs(events) do
		script.on_event(v, cursor_stack_check)
	end
end

script.on_event(defines.events.on_built_entity, function(event)
	local ent = event.entity
	if not ent.valid or ent.type ~= "entity-ghost" or ent.ghost_type ~= "transport-belt" then return end
	local tags = ent.tags
	if not tags or (tags.mpp_belt_planner ~= "main" and tags.mpp_belt_planner ~= "delete") then return end
	local data = storage.players[event.player_index]
	local stack = data and data.belt_planner_stack
	local spec = stack and stack[#stack]
	-- A copy of an earlier planner is not an instruction to extend a new patch.
	if tags.mpp_owner and tags.mpp_owner ~= event.player_index then return end
	if spec and tags.mpp_serial == spec.serial and ent.ghost_name ~= spec.belt_choice then return end
	if tags.mpp_belt_planner == "delete" then ent.destroy(); return end
	
	local position = ent.position
	local gx, gy = position.x, position.y
	local world_direction = ent.direction
	local player = game.get_player(event.player_index) --[[@as LuaPlayer]]
	local surface = ent.surface
	
	ent.destroy()
	
	if not (player and player.valid) then return end
	if not spec or spec.retired or not spec[1] or spec.player ~= player or spec.serial ~= tags.mpp_serial
		or (spec.force and spec.force ~= player.force) or spec.surface ~= surface then
		player.print({"mpp.msg_belt_planner_err_previous_state"})
		return
	end
	local coords = spec.coords
	
	do
		local mid_x, mid_y = coords.gx + coords.w / 2, coords.gy + coords.h / 2
		if math.abs(mid_x - gx) > 100 or math.abs(mid_y - gy) > 100 then
			player.print({"mpp.msg_belt_planner_err_too_far"})
			return
		end
	end
	
	local conv = coord_convert[spec.direction_choice]
	-- local rot = mpp_util.bp_direction[state.direction_choice][direction]
	local belt_direction = mpp_util.clamped_rotation(((-defines.direction[spec.direction_choice]) % ROTATION)-EAST, world_direction)
	local x, y = gx - coords.gx - .5, gy - coords.gy - .5
	local tx, ty = conv(x, y, coords.w, coords.h)
	tx, ty = floor(tx + 1), floor(ty + 1)
	
	---@type BeltinatorState
	local beltinator_state = {
		type = "belt_planner",
		player_index = event.player_index,
		force = player.force,
		belt_quality_choice = spec.belt_quality_choice or "normal",
		deconstruction_choice = spec.deconstruction_choice,
		surface = surface,
		player = player,
		coords = spec.coords,
		direction_choice = spec.direction_choice,
		belt_x = tx,
		belt_y = ty,
		belt_specification = spec,
		belt_choice = spec.belt_choice,
		belt_direction = belt_direction,
		x_start = spec[1].x_start,
	}
	
	storage.immediate_tasks = storage.immediate_tasks or {}
	table.insert(storage.immediate_tasks, beltinator_state)
	script.on_event(defines.events.on_tick, task_runner_handler)
	
end, {{filter = "ghost_type", type = "transport-belt"}})

---@param player_data PlayerData
---@param direction DirectionString
function rotate_direction(player_data, direction)
	
	player_data.choices.direction_choice = direction
	gui.update_direction_section(player_data)
end

script.on_event("mining-patch-planner-keybind-rotate", function(e)
	---@cast e EventData.CustomInputEvent
	if not e.selected_prototype or e.selected_prototype.name ~= "mining-patch-planner" then return end
	local player_index = e.player_index
	local ply = storage.players[player_index] --[[@as PlayerData]]
	local current_direction = ply.choices.direction_choice
	
	if current_direction == "east" then
		rotate_direction(ply, "south")
	elseif current_direction == "south" then
		rotate_direction(ply, "west")
	elseif current_direction == "west" then
		rotate_direction(ply, "north")
	else
		rotate_direction(ply, "east")
	end
	game.get_player(player_index).play_sound{path="utility/rotated_medium"}
end)

script.on_event("mining-patch-planner-keybind-rotate-reversed", function(e)
	---@cast e EventData.CustomInputEvent
	if not e.selected_prototype or e.selected_prototype.name ~= "mining-patch-planner" then return end
	
	local player_index = e.player_index
	local ply = storage.players[player_index] --[[@as PlayerData]]
	local current_direction = ply.choices.direction_choice
	
	if current_direction == "east" then
		rotate_direction(ply, "north")
	elseif current_direction == "south" then
		rotate_direction(ply, "east")
	elseif current_direction == "west" then
		rotate_direction(ply, "south")
	else
		rotate_direction(ply, "west")
	end
	game.get_player(player_index).play_sound{path="utility/rotated_medium"}
end)
