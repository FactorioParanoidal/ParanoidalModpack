-- Paranoidal Autofill: fuel/ammo for hand-placed buildings by the player's own rules.

local compat = require("__paranoidal-autofill__/scripts/compat")
local state = require("__paranoidal-autofill__/scripts/state")
local fill = require("__paranoidal-autofill__/scripts/fill")
local gui = require("__paranoidal-autofill__/scripts/gui")

local L = "paranoidal-autofill."
local REFILL = "paranoidal-autofill-refill"

---------------------------------------------------------------------------
-- Notices

local function item_text(it)
	if it.quality and it.quality ~= "normal" then
		return "[item=" .. it.name .. ",quality=" .. it.quality .. "]"
	end
	return "[item=" .. it.name .. "]"
end

local function show_result(player, entity, moved, missing)
	local parts = {}
	for _, it in ipairs(moved) do
		parts[#parts + 1] = "+" .. it.count .. " " .. item_text(it)
	end
	if #parts > 0 then
		player.create_local_flying_text({
			text = table.concat(parts, "  "), position = entity.position, surface = entity.surface,
		})
	elseif #missing > 0 then
		local icons = {}
		for _, it in ipairs(missing) do icons[#icons + 1] = item_text(it) end
		player.create_local_flying_text({
			text = { L .. "missing", table.concat(icons, " ") }, position = entity.position,
			surface = entity.surface, color = { 1, 0.6, 0.4 },
		})
	end
end

---------------------------------------------------------------------------
-- Filling

local function source_inventory(player)
	local character = player.character
	if character and character.valid then
		return character.get_main_inventory()
	end
	return player.get_main_inventory()
end

local function enabled_rule(data, entity_name)
	local rule = state.rule_for(data, entity_name)
	if rule and rule.enabled and #rule.items > 0 then return rule end
end

-- Returns true if something was moved.
local function fill_entity(player, data, entity, quiet_missing, source)
	local rule = enabled_rule(data, entity.name)
	if not rule then return false end
	source = source or source_inventory(player)
	if not source then return false end
	local moved, missing = fill.fill(entity, rule.items, source)
	if #moved > 0 or (not quiet_missing and #missing > 0) then show_result(player, entity, moved, missing) end
	return #moved > 0
end

---------------------------------------------------------------------------
-- Built by hand: filled on the next tick, after other mods have handled the event
-- (some of them replace or fill buildings on build).

local on_tick, register_modes
local listening = false

local function update_tick_handler()
	local needed = (storage.pending ~= nil and next(storage.pending) ~= nil) or storage.pending_filters ~= nil
	if needed == listening then return end
	script.on_event(defines.events.on_tick, needed and on_tick or nil)
	listening = needed
end

on_tick = function()
	local pending, filters = storage.pending, storage.pending_filters
	storage.pending_filters = nil
	if filters then
		for index in pairs(filters) do
			local player = game.get_player(index)
			if player and player.connected then gui.refresh_filters(player, true) end
		end
	end
	if pending[1] then storage.pending = {} end
	for _, job in ipairs(pending) do
		local entity = job.entity
		local player = entity and entity.valid and game.get_player(job.player)
		if player and player.connected and entity.force == player.force
			and (job.body == nil or job.body == (player.character or false))
			and (not job.controller or player.controller_type == job.controller)
			and (not job.force or job.force == player.force) and (not job.world or job.world == entity.surface)
			and entity.surface_index == player.physical_surface_index and not entity.to_be_deconstructed() then
			local data = storage.players[player.index]
			if data and data.on_build then
				fill_entity(player, data, entity, false)
			end
		end
	end
	update_tick_handler()
end

local function on_built(event)
	local entity = event.entity
	if not (entity and entity.valid and event.player_index) or entity.type == 'entity-ghost' or entity.type == 'tile-ghost' then return end
	local data = storage.players[event.player_index]
	if not (data and data.on_build and enabled_rule(data, entity.name)) then return end
	local player = game.get_player(event.player_index)
	if not (player and player.connected and player.force == entity.force) then return end
	-- A deferred build must not draw from a replacement character. False records
	-- a controller with no body; nil is reserved for pending jobs in older saves.
	local body = player.character
	table.insert(storage.pending, { player = event.player_index, entity = entity, unit = entity.unit_number,
		body = body or false, controller = not body and player.controller_type or nil,
		force = entity.force, world = entity.surface, name = entity.name })
	update_tick_handler()
end

-- IC replaces burners with a hidden twin without raising another native build.
-- Only a placement reports a player, including when IC handles the native
-- build first. A late handoff without a player can only redirect an order.
local function on_mode_build(event)
	local entity = event.entity
	if not (entity and entity.valid and event.old_unit_number and entity.unit_number) then return end
	for _, job in ipairs(storage.pending or {}) do
		if job.unit == event.old_unit_number then
			if (not event.player_index or event.player_index == job.player) and job.world == entity.surface
				and job.force == entity.force and compat.canonical(job.name) == compat.canonical(entity.name) then
				job.entity, job.unit, job.name = entity, entity.unit_number, entity.name
			end
			return
		end
	end
	if event.player_index then on_built(event) end
end

register_modes = function()
	local api = remote.interfaces['ic-more-qualities']
	if api and api.get_mode_build_event then
		script.on_event(remote.call('ic-more-qualities', 'get_mode_build_event'), on_mode_build)
	end
end

---------------------------------------------------------------------------
-- Refill nearby (hotkey and shortcut).

local function refill(player)
	local character = player.character
	if not (character and character.valid) then
		player.create_local_flying_text({ text = { L .. "no-character" }, create_at_cursor = true })
		return
	end
	local data = state.player(player.index)
	local names = {}
	for _, rule in ipairs(data.rules) do
		if rule.enabled and #rule.items > 0 and prototypes.entity[rule.entity] then
			names[#names + 1] = rule.entity
			for _, variant in ipairs(compat.variants(rule.entity) or {}) do
				names[#names + 1] = variant
			end
		end
	end
	local any = false
	local source = character.get_main_inventory()
	if #names > 0 and source then
		local found = character.surface.find_entities_filtered({
			position = character.position, radius = character.reach_distance + 2,
			name = names, force = character.force,
		})
		for _, entity in ipairs(found) do
			if entity.valid and not entity.to_be_deconstructed() and character.can_reach_entity(entity) then
				if fill_entity(player, data, entity, true, source) then any = true end
			end
		end
	end
	if not any then
		player.create_local_flying_text({ text = { L .. "nothing-nearby" }, create_at_cursor = true })
	end
end

---------------------------------------------------------------------------
-- Lifecycle

local function setup_player(player)
	state.player(player.index)
	gui.ensure_button(player)
end

script.on_init(function()
	state.init()
	register_modes()
	for _, player in pairs(game.players) do setup_player(player) end
end)

script.on_configuration_changed(function()
	state.init()
	register_modes()
	compat.reset()
	storage.pending_filters = nil
	state.validate_all()
	for _, player in pairs(game.players) do
		gui.close(player)
		state.player(player.index)
		gui.recreate_button(player)
	end
	update_tick_handler()
end)

script.on_load(function()
	-- Only re-register handlers; storage is not touched here.
	register_modes()
	update_tick_handler()
end)

script.on_event(defines.events.on_player_created, function(event)
	local player = game.get_player(event.player_index)
	if player then setup_player(player) end
end)

script.on_event(defines.events.on_player_joined_game, function(event)
	local player = game.get_player(event.player_index)
	if player then
		gui.ensure_button(player)
		gui.refresh_filters(player, true)
	end
end)

script.on_event(defines.events.on_player_removed, function(event)
	state.invalidate(storage.players[event.player_index])
	storage.players[event.player_index] = nil
	if storage.pending_filters then storage.pending_filters[event.player_index] = nil end
	-- A new player may reuse the index before the deferred pass.
	local pending = storage.pending
	if pending and pending[1] then
		local keep = 0
		for i, job in ipairs(pending) do
			if job.player ~= event.player_index then
				keep = keep + 1
				if keep ~= i then pending[keep] = job end
			end
		end
		for i = #pending, keep + 1, -1 do pending[i] = nil end
		update_tick_handler()
	end
end)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
	if event.setting ~= "gu_button_style_setting" then return end
	if event.player_index then
		local player = game.get_player(event.player_index)
		if player then gui.recreate_button(player) end
	else
		for _, player in pairs(game.players) do gui.recreate_button(player) end
	end
end)

-- A research reset can send many events in a single tick. Refresh only open
-- learned pickers, once, after other mods have updated their recipe flags.
local function queue_filters(player)
	local data = storage.players and storage.players[player.index]
	if not data or data.show == 'all' or not player.gui.screen[gui.FRAME] then return end
	storage.pending_filters = storage.pending_filters or {}
	storage.pending_filters[player.index] = true
	update_tick_handler()
end
script.on_event({defines.events.on_research_finished, defines.events.on_research_reversed,
	defines.events.on_technology_effects_reset, defines.events.on_force_reset, defines.events.on_forces_merged}, function(event)
	local force = event.force or event.destination or event.research.force
	for _, player in pairs(force.connected_players) do queue_filters(player) end
end)
script.on_event(defines.events.on_player_changed_force, function(event)
	local player = game.get_player(event.player_index)
	if player then queue_filters(player) end
end)
script.on_event({defines.events.on_player_display_resolution_changed, defines.events.on_player_display_scale_changed}, function(event)
	local player = game.get_player(event.player_index)
	if player then gui.resize(player) end
end)

script.on_event(defines.events.on_built_entity, on_built)

script.on_event(REFILL, function(event)
	local player = game.get_player(event.player_index)
	if player then refill(player) end
end)

script.on_event(defines.events.on_lua_shortcut, function(event)
	if event.prototype_name ~= REFILL then return end
	local player = game.get_player(event.player_index)
	if player then refill(player) end
end)

script.on_event(defines.events.on_gui_click, gui.on_click)
script.on_event(defines.events.on_gui_elem_changed, gui.on_elem_changed)
script.on_event(defines.events.on_gui_text_changed, gui.on_text_changed)
script.on_event(defines.events.on_gui_confirmed, gui.on_confirmed)
script.on_event(defines.events.on_gui_checked_state_changed, gui.on_checked)
script.on_event(defines.events.on_gui_switch_state_changed, gui.on_switch)
script.on_event(defines.events.on_gui_closed, gui.on_closed)
