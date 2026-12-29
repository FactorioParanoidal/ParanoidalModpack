local config = require("config")

local function initialize_player(player)
	local preference = storage.mapview[player.index]
	if preference == nil then
		preference = player.game_view_settings.show_minimap
		storage.mapview[player.index] = preference
	end
	return preference
end

local function update_map(player, preference)
	local selected = preference and player.selected
	local wanted = preference and not (selected and selected.valid and config.hide_minimap_on[selected.type])
	local view = player.game_view_settings
	if view.show_minimap ~= wanted then view.show_minimap = wanted end
end

local function display_preference(player, preference)
	update_map(player, preference)
	local button = prototypes.shortcut.minimap
	if button and remote.interfaces["Shortcuts-ick"] and button.action == "lua" and button.toggleable then
		player.set_shortcut_toggled("minimap", preference)
	end
end

local function init()
	storage.mapview = storage.mapview or {}
	for _, player in pairs(game.players) do display_preference(player, initialize_player(player)) end
end

local function toggle_preference(index)
	local player = game.get_player(index)
	if not (player and player.valid and storage.mapview) then return end
	-- A selection may hide the map temporarily. Toggle the underlying preference,
	-- not the current visibility of the automatically hidden map.
	local preference = not initialize_player(player)
	storage.mapview[player.index] = preference
	display_preference(player, preference)
	return preference
end

local function toggle_map(event)
	toggle_preference(event.player_index)
end

remote.add_interface("more-minimap-autohide-017", {
	toggle_preference = toggle_preference,
	get_preference = function(index)
		if storage.mapview then return storage.mapview[index] end
	end,
})

local function toggle_view(field)
	return function(event)
		local player = game.get_player(event.player_index)
		if not (player and player.valid) then return end
		local view = player.game_view_settings
		view[field] = not view[field]
	end
end

for _, hotkey in ipairs(config.hotkeys) do
	if hotkey.enabled then
		script.on_event(hotkey.name, hotkey.field and toggle_view(hotkey.field) or toggle_map)
	end
end

for _, enabled in pairs(config.hide_minimap_on) do
	if enabled then
		script.on_event(defines.events.on_selected_entity_changed, function(event)
			if not storage.mapview[event.player_index] then return end
			local player = game.get_player(event.player_index)
			if player and player.valid then update_map(player, true) end
		end)
		break
	end
end

script.on_init(init)
script.on_configuration_changed(init)
script.on_event({defines.events.on_player_created, defines.events.on_player_joined_game,
	defines.events.on_player_controller_changed}, function(event)
	local player = game.get_player(event.player_index)
	if player and player.valid then display_preference(player, initialize_player(player)) end
end)
script.on_event(defines.events.on_player_removed, function(event)
	if storage.mapview then storage.mapview[event.player_index] = nil end
end)
