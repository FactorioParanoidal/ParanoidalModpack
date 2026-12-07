local mpp_util = require("mpp.mpp_util")
local belt_planner = require("mpp.belt_planner")

local task_runner = {}

local function release_layout(state)
	local inventory = state.blueprint_inventory
	if inventory and inventory.valid then inventory.destroy() end
	local preview = state._preview_rectangle
	if preview and preview.valid then preview.destroy() end
end

local function live_job(state)
	local player, surface = state.player, state.surface
	return surface and surface.valid and player and player.valid and storage.players[player.index]
		and game.get_player(player.index) == player
end

function task_runner.remove_player_tasks(index)
	for _, queue in ipairs{storage.tasks, storage.immediate_tasks} do
		for i = #queue, 1, -1 do
			local task = queue[i]
			local player = task.player
			if task.player_index == index or (player and player.valid and player.index == index) then
				if task.type == "layout" then release_layout(task) end
				table.remove(queue, i)
			end
		end
	end
end

function task_runner.mining_patch_task(state)
	-- Queues from older saves may have an invalid LuaPlayer but no saved index.
	if not live_job(state) then
		release_layout(state)
		table.remove(storage.tasks, 1)
		return
	end
	local layout = algorithm.layouts[state.layout_choice]

	local last_callback = state._callback
	---@type TickResult
	local tick_result

	if not __DebugAdapter then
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

	if last_callback == tick_result then
		if __DebugAdapter then
			table.remove(storage.tasks, 1)
		else
			error("Схема "..state.layout_choice.." шаг "..tostring(tick_result).." снова вызвал себя")
		end
	elseif tick_result == nil then
		if __DebugAdapter then
			game.print(("Обратный вызов макета %s после вызова %s не вернул результат"):format(state.layout_choice, state._callback))
			table.remove(storage.tasks, 1)

			---@type PlayerData
			local player_data = storage.players[state.player.index]
			player_data.last_state = nil
			if state._preview_rectangle and state._preview_rectangle.valid then
				state._preview_rectangle.destroy()
			end
			mpp_util.update_undo_button(player_data)
		else
			error("Макет "..state.layout_choice.." не содержит имени обратного вызова")
		end
	elseif tick_result == false then
		local player = state.player
		release_layout(state)

		---@type PlayerData
		local player_data = storage.players[player.index]
		state._previous_state = nil
		if last_callback == "finish" then
			for _, ghost in ipairs(state._collected_ghosts) do
				if ghost.valid and ghost.type == "entity-ghost" and ghost.ghost_type == "mining-drill" then
					player_data.tick_expires = math.huge
					player.play_sound{path="utility/build_blueprint_large"}
					break
				end
			end
		end
		if __DebugAdapter then
			player_data.last_state = state
		else
			player_data.last_state = {
				type = state.type,
				player = state.player,
				surface = state.surface,
				resources = state.resources,
				coords = state.coords,
				layout_choice = state.layout_choice,
				direction_choice = state.direction_choice,
				belts = state.belts,
				belt_choice = state.belt_choice,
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
	if live_job(state) then belt_planner.layout(state) end
end

return task_runner
