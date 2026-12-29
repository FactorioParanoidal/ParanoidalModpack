-- Item and fluid memory units: one scheduler and one set of event handlers for both kinds.
--   storage.units        - item units (plain and logistic), see scripts/item-unit.lua
--   storage.fluid_units  - fluid units, see scripts/fluid-unit.lua

local shared = require "scripts.shared"
local item_unit = require "scripts.item-unit"
local fluid_unit = require "scripts.fluid-unit"
local variants = require "scripts.variants"
local gui = require "scripts.gui"
local optics = require "scripts.quantum.vector.stage"
local takeover = require "scripts.takeover"
local registry = require "scripts.registry"
local parts = require "scripts.parts"
local archive = require "scripts.archive"

local update_slots = shared.update_slots

local function setup()
	storage.units = storage.units or {}
	storage.fluid_units = storage.fluid_units or {}
	storage.renames = storage.renames or {}
	storage.blank_gui_inventories = storage.blank_gui_inventories or {}
	storage.open_guis = storage.open_guis or {}

	local picker = remote.interfaces["PickerDollies"]
	if picker and picker.add_blacklist_name then
		for _, name in ipairs(item_unit.names) do
			remote.call("PickerDollies", "add_blacklist_name", name, true)
		end
		for _, name in ipairs({fluid_unit.name, item_unit.combinator_name, fluid_unit.combinator_name,
			item_unit.powersource_name, fluid_unit.powersource_name, archive.power_name}) do
			remote.call("PickerDollies", "add_blacklist_name", name, true)
		end
	end
end

-- Recheck a stable external signal/indicator once a minute, spread over the
-- existing visits. Never schedule a sweep of the whole registry.
local function update_list(list, units, kind, phase)
	for i = 1, #list do
		local unit_number = list[i]
		local unit_data = units[unit_number]
		if unit_data then kind.update(unit_data, unit_number, false, unit_number % 60 == phase) end
	end
end

local sync_scheduler
local function update_units(event)
	parts.expire_clone_proofs(event.tick)
	if storage.pds_pending_parts then
		parts.retire_unclaimed_parts(event.tick, item_unit, fluid_unit)
		if not storage.pds_pending_parts then sync_scheduler() end
	end
	shared.hide_due_warnings(event.tick)
	local slot = event.tick % update_slots
	local units, fluids = storage.units, storage.fluid_units
	local item_bucket, fluid_bucket = registry.due(units, slot), registry.due(fluids, slot)
	local phase = math.floor(event.tick / 60) % 60
	update_list(item_bucket, units, item_unit, phase)
	update_list(fluid_bucket, fluids, fluid_unit, phase)
end

local scheduled = false
sync_scheduler = function()
	local wanted = (storage.units and next(storage.units) ~= nil) or
		(storage.fluid_units and next(storage.fluid_units) ~= nil) or storage.pds_pending_parts ~= nil
	if wanted ~= scheduled then
		script.on_nth_tick(shared.update_rate, wanted and update_units or nil)
		scheduled = wanted
	end
end
registry.population_changed = function()
	sync_scheduler()
	-- No later phase can consume cancelled pulses once the last body is gone.
	if not scheduled then
		storage.pds_warning_hides = nil
		parts.expire_clone_proofs()
	end
end

script.on_init(setup)
script.on_load(function()
	sync_scheduler()
	archive.sync()
	gui.on_load()
end)

script.on_configuration_changed(function(changes)
	setup()
	registry.invalidate(storage.units)
	registry.invalidate(storage.fluid_units)
	shared.reset_power_multiplier()
	shared.reset_indicators()
	local fluid_revision = shared.revision("fluid")
	local item_revision, quality_revision = shared.revision("item"), shared.revision("quality")
	shared.record_migrations(changes)

	-- Render objects are rebuilt from scratch.
	rendering.clear(script.mod_name)
	for unit_number, unit_data in pairs(storage.units) do
		item_unit.migrate(unit_number, unit_data, item_revision, quality_revision)
	end
	for unit_number, unit_data in pairs(storage.fluid_units) do
		fluid_unit.migrate(unit_number, unit_data, fluid_revision)
	end
	takeover.run()
	sync_scheduler()
	archive.sync()
end)

-- Event filters.
local unit_filter = {}
for _, name in ipairs(item_unit.names) do unit_filter[#unit_filter + 1] = {filter = "name", name = name} end
unit_filter[#unit_filter + 1] = {filter = "name", name = fluid_unit.name}

-- See both item and fluid ghosts so blueprints cannot carry stored stock.
local build_filter = {}
for _, filter in ipairs(unit_filter) do build_filter[#build_filter + 1] = filter end
for _, filter in ipairs(unit_filter) do build_filter[#build_filter + 1] = {filter = "ghost_name", name = filter.name} end

local clone_filter = {}
for _, filter in ipairs(unit_filter) do clone_filter[#clone_filter + 1] = filter end
for _, name in ipairs({item_unit.powersource_name, item_unit.combinator_name, fluid_unit.powersource_name, fluid_unit.combinator_name}) do
	clone_filter[#clone_filter + 1] = {filter = "name", name = name}
end

-- A ghost placed from a packed unit can inherit its tags. Any ghost-mediated build (robots with a plain unit,
-- blueprint, undo, super-force build) would then restore the contents while the packed item stays in the
-- inventory. Only our keys are dropped; tags of other mods stay.
local function clear_ghost_tags(ghost)
	local tags = ghost.tags
	if not (tags and (tags.name ~= nil or tags.count ~= nil or tags.pds_quality_stock ~= nil)) then return end
	tags.name, tags.count = nil, nil
	if ghost.ghost_name == fluid_unit.name then
		tags.temperature, tags.pds_fluid_revision, tags.pds_fluid_residual = nil, nil, nil
	else
		tags.quality, tags.pds_item_revision, tags.pds_quality_revision = nil, nil, nil
		tags.pds_quality_stock, tags.pds_priority, tags.pds_pin = nil, nil, nil
	end
	ghost.tags = next(tags) and tags or nil
end

local function on_created(event)
	local entity = event.entity
	if not (entity and entity.valid) then return end
	local name = entity.name
	if name == "entity-ghost" then
		if variants.variants[entity.ghost_name] or entity.ghost_name == fluid_unit.name then clear_ghost_tags(entity) end
		return
	end
	local kind, units
	if variants.variants[name] then
		kind, units = item_unit, storage.units
	elseif name == fluid_unit.name then
		kind, units = fluid_unit, storage.fluid_units
	else
		return
	end
	if units[entity.unit_number] then return end

	-- Only a consumed packed item owns stock. Even an old tagged ghost revived
	-- by a robot with an ordinary shell (or by script, with no item) is empty.
	local packed_name = kind == fluid_unit and fluid_unit.packed_name or variants.packed_name(name)
	local stack = event.stack
	if event.consumed_items then
		stack = event.consumed_items.find_item_stack{name = packed_name, quality = entity.quality.name}
	end
	local tags = stack and stack.valid and stack.valid_for_read and stack.name == packed_name and stack.tags or nil
	kind.register(entity, tags)
end

script.on_event(defines.events.on_built_entity, on_created, build_filter)
script.on_event(defines.events.on_robot_built_entity, on_created, unit_filter)
script.on_event(defines.events.script_raised_built, on_created, build_filter)
script.on_event(defines.events.script_raised_revive, on_created, unit_filter)
script.on_event(defines.events.on_space_platform_built_entity, on_created, unit_filter)

clone_filter[#clone_filter + 1] = {filter = "name", name = archive.power_name}
local fluid_parts = {[fluid_unit.name] = true, [fluid_unit.powersource_name] = true, [fluid_unit.combinator_name] = true}
script.on_event(defines.events.on_entity_cloned, function(event)
	local source, destination = event.source, event.destination
	if not (source.valid and destination.valid) then return end
	if source.name == archive.power_name then
		destination.destroy()
	elseif fluid_parts[source.name] then
		fluid_unit.on_cloned(source, destination)
	else
		item_unit.on_cloned(source, destination)
	end
	if storage.pds_pending_parts and not scheduled then sync_scheduler() end
end, clone_filter)

-- The record of a unit entity and its kind; nil if it is not ours.
local function find_unit(unit_number)
	local unit_data = storage.units[unit_number]
	if unit_data then return unit_data, item_unit end
	unit_data = storage.fluid_units[unit_number]
	if unit_data then return unit_data, fluid_unit end
	return nil
end

-- Mined units keep their contents in a packed item; destroyed units lose everything.
local mined_events = {[defines.events.on_player_mined_entity]=true,[defines.events.on_robot_mined_entity]=true,
	[defines.events.on_space_platform_mined_entity]=true}
local function on_removed(event)
	local entity = event.entity
	if not (entity and entity.valid) then return end
	local unit_number = entity.unit_number
	local unit_data, kind = find_unit(unit_number)
	if not unit_data then return end
	if mined_events[event.name] and event.buffer then kind.pack(unit_data, entity, event.buffer) end
	kind.forget(unit_number, unit_data)
end

script.on_event(defines.events.on_player_mined_entity, on_removed, unit_filter)
script.on_event(defines.events.on_robot_mined_entity, on_removed, unit_filter)
script.on_event(defines.events.on_space_platform_mined_entity, on_removed, unit_filter)
script.on_event(defines.events.on_entity_died, on_removed, unit_filter)
script.on_event(defines.events.script_raised_destroy, on_removed, unit_filter)

-- Units removed without an event (chunk or surface deletion, destroy() by a script).
script.on_event(defines.events.on_object_destroyed, function(event)
	if event.type ~= defines.target_type.entity then return end
	local unit_data, kind = find_unit(event.useful_id)
	if unit_data then
		kind.forget(event.useful_id, unit_data, true)
	end
end)

-- Bank item stacks before robots can evacuate the chest. A fluid mark is not a withdrawal.
local function pre_mined(event)
	local entity = event.entity
	if not (entity and entity.valid) then return end
	local unit_data, kind = find_unit(entity.unit_number)
	if not unit_data then return end
	if unit_data.archive_guard and event.name == defines.events.on_marked_for_deconstruction then
		local player = event.player_index and game.get_player(event.player_index)
		entity.cancel_deconstruction(player and player.force or entity.force, player)
		if player then player.create_local_flying_text{text={"pds-archive.protected"}, create_at_cursor=true} end
		return
	end
	-- A connected segment would redistribute after every mark, including a
	-- cancelled one. Fluid is banked exactly once by fluid_unit.pack at mining.
	if kind ~= fluid_unit then
		kind.pre_mined(unit_data)
		if event.name ~= defines.events.on_marked_for_deconstruction then shared.shell_witness(unit_data, event.tick) end
	end
end

script.on_event(defines.events.on_pre_player_mined_item, pre_mined, unit_filter)
script.on_event(defines.events.on_robot_pre_mined, pre_mined, unit_filter)
script.on_event(defines.events.on_marked_for_deconstruction, pre_mined, unit_filter)
script.on_event(defines.events.on_space_platform_pre_mined, pre_mined, unit_filter)
script.on_event(defines.events.on_marked_for_upgrade, function(event)
	local entity = event.entity
	if not entity.valid then return end
	local unit = storage.units[entity.unit_number]
	if not unit or not unit.archive_guard then return end
	local player = event.player_index and game.get_player(event.player_index)
	entity.cancel_upgrade(player and player.force or entity.force, player)
	if player then player.create_local_flying_text{text={"pds-archive.protected"}, create_at_cursor=true} end
end, unit_filter)

local function change_unit_power(kind, units)
	for unit_number, unit_data in pairs(units) do
		unit_data.power_stacks = nil
		if kind.ensure_valid(unit_data, unit_number) then
			shared.update_power_usage(unit_data, kind.total(unit_data))
		end
	end
end

local function refresh_indicators(kind, units)
	for _, unit_data in pairs(units) do
		if unit_data.entity and unit_data.entity.valid then kind.refresh_indicators(unit_data) end
	end
end

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
	if event.setting == shared.power_setting then
		shared.reset_power_multiplier()
		change_unit_power(item_unit, storage.units)
		change_unit_power(fluid_unit, storage.fluid_units)
	elseif event.setting == shared.indicators_setting then
		shared.reset_indicators()
		-- Refresh only world objects. The player's camera geometry belongs to
		-- an open GUI, not to the world-indicator setting.
		refresh_indicators(item_unit, storage.units)
		refresh_indicators(fluid_unit, storage.fluid_units)
	end
end)

script.on_event(defines.events.on_player_removed, function(event)
	local inventories = storage.blank_gui_inventories
	local inventory = inventories[event.player_index]
	if inventory and inventory.valid then inventory.destroy() end
	inventories[event.player_index] = nil
	gui.on_player_removed(event)
end)

script.on_event(defines.events.on_force_created, optics.force_created)
script.on_event(defines.events.on_surface_cleared, optics.surface_cleared)
script.on_event(defines.events.on_gui_click, gui.on_gui_click)
script.on_event(defines.events.on_gui_selection_state_changed, gui.on_gui_selection_state_changed)
script.on_event(defines.events.on_gui_elem_changed, gui.on_gui_elem_changed)
script.on_event(defines.events.on_gui_confirmed, gui.on_gui_confirmed)
script.on_event(defines.events.on_gui_checked_state_changed, gui.on_gui_checked_state_changed)
script.on_event({defines.events.on_player_display_resolution_changed, defines.events.on_player_display_scale_changed,
	defines.events.on_player_display_density_scale_changed}, gui.on_display_changed)
script.on_event(defines.events.on_gui_opened, gui.on_gui_opened)
script.on_event(defines.events.on_gui_closed, gui.on_gui_closed)
script.on_event({defines.events.on_player_changed_surface, defines.events.on_player_changed_force}, gui.on_player_changed_surface)
script.on_event(defines.events.on_player_controller_changed, gui.on_display_changed)
