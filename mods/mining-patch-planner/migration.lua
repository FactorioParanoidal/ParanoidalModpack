local current_version = require("mpp.version")
local conf = require("configuration")
local enums = require("mpp.enums")

-- resetting a GUI manually from console
-- /c __mining-patch-planner__ game.player.gui.screen.mpp_settings_frame.destroy()

---@param player LuaPlayer
local function reset_gui(player, player_data)
	local root = player.gui.left["mpp_settings_frame"] or player.gui.screen["mpp_settings_frame"]
	if root then
		root.destroy()
	end
	local cursor_stack = player.cursor_stack
	if cursor_stack and cursor_stack.valid and cursor_stack.valid_for_read and cursor_stack.name == "mining-patch-planner" then
		cursor_stack.clear()
	end
	
	player_data.gui = {
		section = {},
		tables = {},
		selections = {},
		advanced_settings = nil,
		filtering_settings = nil,
		blueprint_add_button = nil,
		blueprint_add_section = nil,
		blueprint_receptacle = nil,
		layout_dropdown = nil,
		quality_toggle = nil,
	}
end

script.on_configuration_changed(function(config_changed_data)
	local version = storage.version or 0
	storage.version = current_version
	local game_players = game.players
	
	local upgrade = config_changed_data.mod_changes["mining-patch-planner"] and version < current_version
	storage.tasks = storage.tasks or {}
	storage.immediate_tasks = storage.immediate_tasks or {}
	-- The UI is rebuilt below, but pending layouts own snapshots of the old
	-- choices. Check those at the queue head, not on load or every normal tick.
	for _, task in ipairs(storage.tasks) do task.resume_row = 1 end
	if upgrade then conf.initialize_deconstruction_filter() end
	for player_index, data in pairs(storage.players) do
		local player = game_players[player_index]
		if player then
			reset_gui(player, data)
			if upgrade then conf.update_player_data(player_index) end
			conf.update_player_quality_data(player_index)
		end
	end
	
end)
