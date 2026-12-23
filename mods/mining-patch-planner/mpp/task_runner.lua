local mpp_util = require("mpp.mpp_util")
local belt_planner = require("mpp.belt_planner")

local task_runner = {}

local function release_layout(state, keep_results)
	local inventory = state.blueprint_inventory
	if inventory and inventory.valid then inventory.destroy() end
	local preview = state._preview_rectangle
	if preview and preview.valid then preview.destroy() end
	state.blueprint_inventory, state._preview_rectangle = nil, nil
	if not keep_results then
		for _, obj in pairs(state._render_objects or {}) do
			if obj.valid then obj.destroy() end
		end
	end
end

local function live_job(state)
	local player, surface = state.player, state.surface
	return surface and surface.valid and player and player.valid and storage.players[player.index]
		and game.get_player(player.index) == player and not state.cancelled
		and (not state.force or (state.force.valid and state.force == player.force))
end

local function restore_undo(state, excluded_surface)
	local previous = state._previous_state or state._undo_fallback
	if not previous or previous.surface == excluded_surface or not live_job(state) then return end
	local data = storage.players[state.player.index]
	if not data.last_state and previous.surface.valid and previous.player == state.player
		and (not previous.force or previous.force == state.player.force) then
		data.last_state = previous
		mpp_util.update_undo_button(data)
	end
end

-- A force change retires both queues. Surface cleanup must leave jobs on
-- unrelated surfaces intact. Never remove another job after a nested event.
function task_runner.remove_player_tasks(index, surface)
	for _, queue in ipairs{storage.tasks or {}, storage.immediate_tasks or {}} do
		for i = #queue, 1, -1 do
			local task = queue[i]
			local player = task.player
			if (surface and task.surface == surface) or (index and
				(task.player_index == index or (player and player.valid and player.index == index))) then
				-- A cleared surface invalidates this layout, not the undo entry
				-- it borrowed from a different surface while computing a new plan.
				if surface and queue == storage.tasks then restore_undo(task, surface) end
				task.cancelled = true
				if queue == storage.tasks then release_layout(task) end
				table.remove(queue, i)
			elseif surface and task._undo_fallback and task._undo_fallback.surface == surface then
				task._undo_fallback = nil
			end
		end
	end
end

local function abandon(state, no_targets)
	if storage.tasks[1] ~= state then return end
	table.remove(storage.tasks, 1)
	release_layout(state)
	if no_targets or not next(state._collected_ghosts or {}) then restore_undo(state) end
end

-- A configuration change can remove a prototype after selection but before
-- clearing the old patch. Placement's per-ghost skip would already be too late.
local function known_quality(name)
	return not name or (prototypes.quality[name] and (script.feature_flags.quality or name == "normal"))
end

local function entity(name, quality, kind)
	local prototype = name and prototypes.entity[name]
	if prototype and (not kind or prototype.type == kind) and known_quality(quality) then return prototype end
end

local function can_resume(state, layout)
	local first = state.resume_row
	if first == 1 then
		local drill = entity(state.miner_choice, state.miner_quality_choice, "mining-drill")
		if not drill or not drill.vector_to_place_result then return false end
		local dominant = state.ore_filtering_selected or (state.resource_counts and state.resource_counts[1] or {}).name
		local ore = entity(dominant, nil, "resource")
		if not ore or not drill.resource_categories[ore.resource_category] then return false end
		local options = layout.restrictions
		if options.belt_available then
			if not entity(state.belt_choice, state.belt_quality_choice, "transport-belt") then return false end
			local underground = state.belt and state.belt.related_underground_belt
			if options.uses_underground_belts and not entity(underground, nil, "underground-belt") then return false end
		end
		if options.logistics_available and not entity(state.logistics_choice, state.logistics_quality_choice) then return false end
		if options.pole_available and state.pole_choice ~= "none" and state.pole_choice ~= "zero_gap"
			and not entity(state.pole_choice, state.pole_quality_choice, "electric-pole") then return false end
		if options.pipe_available and state.pipe_choice ~= "none" and (state.place_pipes or state.requires_fluid
			or state.force_pipe_placement_choice or layout.name == "pipe")
			and not entity(state.pipe_choice, state.pipe_quality_choice, "pipe") then return false end
	end
	-- Inspect each source row only once, not every tiling of the blueprint.
	-- Pipe jobs may already have expanded a pair whose underground part vanished.
	local blueprint = layout.name == "blueprints"
	local rows = blueprint and state.cache and state.cache.entities or (not blueprint and state.builder_pipes or nil)
	if blueprint and not rows then return false end
	if rows then
		local last = math.min(#rows, first + math.max(1, math.ceil(100 * (state.performance_scaling or 1))) - 1)
		for i = first, last do
			local row = rows[i]
			if not entity(row.name, row.quality) then return false end
			for _, plan in pairs(row.items or {}) do
				local id = plan.id
				if not id or not prototypes.item[id.name] or not known_quality(id.quality) then return false end
			end
		end
		if last < #rows then state.resume_row = last + 1; return nil end
	end
	state.resume_row = nil
	return true
end

function task_runner.mining_patch_task(state)
	-- Queues from older saves may have an invalid LuaPlayer but no saved index.
	local layout = algorithm.layouts[state.layout_choice]
	if not live_job(state) then return abandon(state) end

	local last_callback = state._callback
	---@type TickResult
	local tick_result

	local ready = layout ~= nil and type(layout[last_callback]) == "function"
	if ready and state.resume_row then
		ready = can_resume(state, layout)
		if ready == nil then return end -- resume at the next source row, without advancing the layout
	end
	if not ready then
		-- A removed callback or target cannot finish the job, but an already
		-- placed batch must remain accessible to Undo. Never restart the layout.
		last_callback, tick_result = nil, false
	elseif not __DebugAdapter then
		tick_result = layout:tick(state)
	else
		local success
		success, tick_result = pcall(layout.tick, layout, state)
		if success == false then
			game.print(tick_result)
			-- Retire the job but do not report a successful finish.
			last_callback, tick_result = nil, false
		end
	end

	if storage.tasks[1] ~= state then return end
	if not live_job(state) then return abandon(state) end
	if last_callback == tick_result then
		if __DebugAdapter then
			return abandon(state)
		else
			error("Схема "..state.layout_choice.." шаг "..tostring(tick_result).." снова вызвал себя")
		end
	elseif tick_result == nil then
		if __DebugAdapter then
			game.print(("Обратный вызов макета %s после вызова %s не вернул результат"):format(state.layout_choice, state._callback))
			return abandon(state)
		else
			error("Макет "..state.layout_choice.." не содержит имени обратного вызова")
		end
	elseif tick_result == false then
		local has_targets, has_drill = mpp_util.undo_targets(state, last_callback == "finish")
		if last_callback ~= "finish" and not has_targets then return abandon(state, true) end
		local player = state.player
		release_layout(state, true)
		---@type PlayerData
		local player_data = storage.players[player.index]
		state._previous_state, state._undo_fallback = nil, nil
		local frame = player.gui.screen["mpp_settings_frame"]
		-- A revived drill may leave pipes, tiles or belts to undo. Lifetime
		-- belongs to the new plan, not to the previous player's cursor event.
		player_data.tick_expires = 0
		if has_targets then
			player_data.tick_expires = frame and frame.visible and math.huge
				or game.tick + mpp_util.get_display_duration(player.index)
			if has_drill then player.play_sound{path="utility/build_blueprint_large"} end
		end
		if __DebugAdapter then
			player_data.last_state = state
		else
			player_data.last_state = {
				type = state.type,
				player = state.player,
				force = state.force or state.player.force,
				surface = state.surface,
				resources = state.resources,
				coords = state.coords,
				layout_choice = state.layout_choice,
				direction_choice = state.direction_choice,
				belts = state.belts,
				belt_choice = state.belt_choice,
				belt_quality_choice = state.belt_quality_choice,
				deconstruction_choice = state.deconstruction_choice,
				belt_planner_belts = state.belt_planner_belts,
				_preview_rectangle = state._preview_rectangle,
				_collected_ghosts = state._collected_ghosts,
				_render_objects = state._render_objects,
				_lane_info_rendering = state._lane_info_rendering,
			}
		end

		table.remove(storage.tasks, 1)
		mpp_util.update_undo_button(player_data)
	elseif tick_result ~= true then
		state._callback = tick_result
	end
end

---@param state BeltinatorState
function task_runner.belt_plan_task(state)
	if not live_job(state) then return end
	local data = storage.players[state.player.index]
	local steps = data.belt_planner_stack or {}
	local spec = state.belt_specification
	if not spec or steps[#steps] ~= spec or spec.retired or not spec[1] then return end
	if spec.player ~= state.player or spec.surface ~= state.surface or (spec.force and spec.force ~= state.player.force) then return end
	local belt = prototypes.entity[state.belt_choice]
	if not belt or belt.type ~= "transport-belt" or spec.belt_choice ~= state.belt_choice then return end
	if script.feature_flags.quality and not prototypes.quality[state.belt_quality_choice or "normal"] then return end
	return belt_planner.layout(state)
end

return task_runner
