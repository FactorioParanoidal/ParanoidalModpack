-- Windows of the item and the fluid memory units.
--
-- Item units: the plain unit replaces its chest window with an item window (one slot + this panel); logistic
-- units keep the chest window, which holds their logistic requests and storage filter, and get the panel beside
-- it. Fluid units: a screen frame instead of the tank window.
--
-- The windows are refreshed every 2 ticks only while one is open: storage.open_guis lists the players with a
-- window, the tick handler is registered while the list is not empty (and re-registered in on_load).

local shared = require "scripts.shared"
local item_unit = require "scripts.item-unit"
local fluid_unit = require "scripts.fluid-unit"
local variants = require "scripts.variants"
local quantum = require "scripts.quantum.panel"

local M = {}

local ITEM_GUI = "pds_memory_unit_gui"
local FLUID_GUI = "pds_fluid_memory_unit_gui"
local NOT_WORKING = "utility/status_not_working"
local YELLOW = "utility/status_yellow"
local WORKING = "utility/status_working"
local EPSILON = shared.epsilon

local function is_logistic(name)
	local variant = variants.variants[name]
	return variant ~= nil and variant.logistic_mode ~= nil
end

local function format_energy(energy)
	return string.format("%.2f", energy * 60 / 1000000) .. "MW"
end

-- The windows are not closed by distance by the game: the mod does it.
local function out_of_reach(player, entity)
	return player.controller_type == defines.controllers.character and not player.can_reach_entity(entity)
end

-- Changes: in reach with a character, or in god/editor mode. Remote view is read-only.
local function can_access(player, entity)
	local controller = player.controller_type
	if controller == defines.controllers.character then return player.can_reach_entity(entity) end
	return controller == defines.controllers.god or controller == defines.controllers.editor
end

local function flying_text(player, text)
	player.create_local_flying_text {text = text, create_at_cursor = true}
end

-- Presentation only. After reload or window replacement the first refresh writes all fields.
local item_views, fluid_views = {}, {}
local function view_for(views, player, gui)
	local id = gui.index
	local view = views[player.index]
	if not view or view.id ~= id then
		view = {id = id}
		views[player.index] = view
	end
	return view
end

local function same(a, b)
	if a == b then return true end
	if type(a) ~= "table" or type(b) ~= "table" then return false end
	for k, v in pairs(a) do if not same(v, b[k]) then return false end end
	for k in pairs(b) do if a[k] == nil then return false end end
	return true
end

local function present(view, key, parent, name, property, value)
	if not same(view[key], value) then
		parent[name][property] = value
		view[key] = value
	end
end

-- Power bar and status line; the kind-specific status is given by `status_of` when the unit is powered.
local function update_power_and_status(content_flow, view, unit_data, status_of)
	local entity = unit_data.entity
	local powersource = unit_data.powersource
	local electric_flow = content_flow.electric_flow
	local energy = powersource.energy
	local buffer_size = powersource.electric_buffer_size
	present(view, "fill", electric_flow, "electricity", "value", buffer_size > 0 and energy / buffer_size or 0)
	local factor = shared.unit_quality_factor(unit_data)
	present(view, "discount", electric_flow, "consumption", "tooltip",
		factor < 1 and {"mod-gui.quality-power-discount", math.floor((1 - factor) * 100 + 0.5)} or "")

	local marked = entity.to_be_deconstructed()
	present(view, "power", electric_flow, "consumption", "caption", marked and "" or format_energy(energy) .. "/" .. format_energy(buffer_size))
	local status, img
	if marked then
		status, img = {"entity-status.marked-for-deconstruction"}, NOT_WORKING
	elseif energy == 0 then
		status, img = {"entity-status.no-power"}, NOT_WORKING
	else
		status, img = status_of()
		if not status then
			if energy < buffer_size * 0.9 then
				status, img = {"entity-status.low-power"}, YELLOW
			else
				status, img = {"entity-status.working"}, WORKING
			end
		end
	end
	local status_flow = content_flow.status_flow
	present(view, "status", status_flow, "status_text", "caption", status)
	present(view, "status_icon", status_flow, "status_sprite", "sprite", img)
	return energy, buffer_size
end

-- Frame body shared by both windows: power bar, status line and the entity preview.
local function add_body(main_frame, entity, preview_visible)
	main_frame.style.width = 448
	local content_frame = main_frame.add {type = "frame", name = "content_frame", direction = "vertical", style = "inside_shallow_frame_with_padding"}
	local content_flow = content_frame.add {type = "flow", name = "content_flow", direction = "vertical"}
	content_flow.style.vertical_spacing = 4
	content_flow.style.margin = {-4, 0, -4, 0}
	content_flow.style.vertical_align = "center"

	local electric_flow = content_flow.add {type = "flow", name = "electric_flow", direction = "horizontal"}
	electric_flow.style.vertical_align = "center"
	electric_flow.style.horizontal_align = "right"
	electric_flow.style.width = 400
	electric_flow.style.bottom_margin = -32
	electric_flow.add {type = "label", name = "consumption"}.style.right_margin = 4
	electric_flow.add {type = "progressbar", name = "electricity", style = "electric_satisfaction_progressbar"}.style.width = 150

	local status_flow = content_flow.add {type = "flow", name = "status_flow", direction = "horizontal"}
	status_flow.style.vertical_align = "center"
	status_flow.style.top_margin = 4
	local status_sprite = status_flow.add {type = "sprite", name = "status_sprite"}
	status_sprite.resize_to_sprite = false
	status_sprite.style.size = {16, 16}
	status_flow.add {type = "label", name = "status_text"}

	local entity_preview = content_flow.add {type = "entity-preview", name = "entity_preview", style = "mu_entity_preview"}
	entity_preview.entity = entity
	entity_preview.visible = preview_visible
	entity_preview.style.height = 72

	local storage_flow = content_flow.add {type = "flow", name = "storage_flow", direction = "horizontal"}
	storage_flow.style.vertical_align = "center"
	storage_flow.add {type = "sprite-button", name = "content_sprite", style = "transparent_slot"}
	storage_flow.add {type = "label", name = "current_storage"}
	return content_flow
end

-- One anchor/focus owner; a compact form above the wide section. Reusing the root upgrades an old
-- open window lazily without changing player.opened or the underlying storage.
local function add_layout(root, entity, preview_visible)
	root.clear()
	root.caption = ""
	root.style = "invisible_frame"
	local dock = root.add {type = "scroll-pane", name = "pds_dock",
		horizontal_scroll_policy = "never", vertical_scroll_policy = "auto"}
	dock.style.padding = 0
	dock.style.width = 468
	local form = dock.add {type = "frame", name = "form", direction = "vertical", caption = {"entity-name." .. entity.name}}
	form.style.maximal_height = 304
	local body = add_body(form, entity, preview_visible)
	form.add {type = "button", name = quantum.toggle_name, style = "mini_button", caption = {"pds-quantum.show"}}
	return body
end

local function refresh_quantum(player, root, view, unit_data, proto, quality, total, unbound_fluid, energy, buffer, force)
	if not view.quantum then view.quantum = {} end
	local q = view.quantum
	if not q.ready then quantum.layout(player, root, q) end
	local tick = game.tick
	if not quantum.due(q, tick, force) then return end
	local fluid = root.tags.fluid == true
	local pending = not proto and (unit_data.item ~= nil or
		(fluid and unbound_fluid ~= nil) or (not fluid and not unit_data.inventory.is_empty()))
	quantum.render(player, root, q, {
		prototype = proto, quality = quality, amount = total, fluid = fluid, pending = pending,
		watts = (unit_data.power or buffer) * 60,
		charge = buffer > 0 and math.max(0, math.min(1, energy / buffer)) or 0,
	}, tick)
end

-- Open window bookkeeping and the conditional refresh handler.
local on_refresh_tick
local function sync_refresh_handler()
	script.on_nth_tick(2, next(storage.open_guis) and on_refresh_tick or nil)
end

local function mark_open(player)
	storage.open_guis[player.index] = true
	sync_refresh_handler()
end

function M.on_load()
	if storage.open_guis and next(storage.open_guis) then script.on_nth_tick(2, on_refresh_tick) end
end

---------------------------------------------------------------------------------------------------
-- Item units
---------------------------------------------------------------------------------------------------

local function owned_stack(player, stack)
	local inventory = storage.blank_gui_inventories[player.index]
	return stack ~= nil and stack.valid and inventory ~= nil and inventory.valid and stack == inventory[1]
end

-- The panel stays only while the specific target it belongs to is open.
local function item_gui_still_open(player, gui)
	if not gui.tags.logistic then
		return player.opened_gui_type == defines.gui_type.item and owned_stack(player, player.opened)
	end
	if player.opened_gui_type ~= defines.gui_type.entity then return false end
	local opened = player.opened
	return opened ~= nil and opened.valid and opened.unit_number == gui.tags.unit_number
end

local function close_item_gui(player)
	item_views[player.index] = nil
	local gui = player.gui.relative[ITEM_GUI]
	if not gui then return end
	local owns_focus = item_gui_still_open(player, gui)
	gui.destroy()
	if owns_focus then player.opened = nil end
end

local populate_item_gui
local function update_item_gui(player, gui, force)
	local unit_data = storage.units[gui.tags.unit_number]
	if not (unit_data and unit_data.entity.valid) or out_of_reach(player, unit_data.entity) then
		close_item_gui(player)
		return
	end
	local entity = unit_data.entity
	if not gui.pds_dock or gui.pds_dock.type ~= "scroll-pane" then
		populate_item_gui(gui, entity)
		item_views[player.index] = nil
	end
	local view = view_for(item_views, player, gui)
	if not unit_data.powersource.valid then
		quantum.invalidate(view.quantum)
		return -- recreated by the next unit update
	end

	local content_flow = gui.pds_dock.form.content_frame.content_flow
	local access = can_access(player, entity)
	local item, quality = unit_data.item, unit_data.quality
	local proto = item and prototypes.item[item]
	local locked = proto ~= nil
	local in_chest = locked and item_unit.inventory_count(unit_data) or 0
	local total = locked and (unit_data.count + in_chest) or 0

	present(view, "storage", content_flow, "storage_flow", "visible", locked)
	present(view, "separator", content_flow, "storage_seperator", "visible", locked)
	present(view, "io", content_flow, "io_flow", "visible", locked)
	present(view, "no_input", content_flow, "mu_no_input_item", "visible", not locked)
	present(view, "can_select", content_flow, "mu_no_input_item", "enabled", access)

	local item_name
	if locked then
		item_name = proto.localised_name
		local flow = content_flow.storage_flow
		present(view, "sprite", flow, "content_sprite", "sprite", "item/" .. item)
		present(view, "quality", flow, "content_sprite", "quality", quality)
		present(view, "icon_tip", flow, "content_sprite", "elem_tooltip", {type = "item-with-quality", name = item, quality = quality})
		local name = item_name
		if quality ~= "normal" and prototypes.quality[quality] then
			name = {"", item_name, " (", prototypes.quality[quality].localised_name, ")"}
		end
		present(view, "amount", flow, "current_storage", "caption",
			{"", "[font=default-semibold][color=255,230,192]", name, ":[/color][/font] ", shared.compactify(total)})
		-- The chest shows only its part (for logistic units, what robots can reach): say where the rest is.
		present(view, "split", flow, "current_storage", "tooltip",
			{"mod-gui.exact-amount-split", shared.format_exact(total), shared.format_exact(in_chest), shared.format_exact(unit_data.count)})

		local io_flow = content_flow.io_flow
		present(view, "insert", io_flow, "mu_bulk_insert", "enabled", access and not unit_data.output_only)
		present(view, "extract", io_flow, "mu_bulk_extract", "enabled", access)
		present(view, "reset", io_flow, "mu_reset_filter", "visible", total == 0)
		present(view, "can_reset", io_flow, "mu_reset_filter", "enabled", access)
	end

	local energy, buffer = update_power_and_status(content_flow, view, unit_data, function()
		if not locked then
			local refused = item_unit.unsafe_item(unit_data)
			return refused and shared.refusal_text(refused) or {"entity-status.no-input-item"}, NOT_WORKING
		elseif unit_data.output_only then
			return {"entity-status.output-only", item_name}, YELLOW
		end
	end)
	refresh_quantum(player, gui, view, unit_data, proto, quality, total, nil, energy, buffer, force)
end

populate_item_gui = function(root, entity)
	-- The chest window of a logistic unit already shows the building.
	local content_flow = add_layout(root, entity, not root.tags.logistic)
	content_flow.add {type = "line", name = "storage_seperator"}

	local tags = {unit_number = entity.unit_number}
	local io_flow = content_flow.add {type = "flow", name = "io_flow", direction = "horizontal"}
	io_flow.style.vertical_align = "center"
	io_flow.add {type = "sprite-button", name = "mu_bulk_insert", style = "inventory_slot", sprite = "bulk-insert", tooltip = {"mod-gui.bulk-insert"}, tags = tags}
	io_flow.add {type = "sprite-button", name = "mu_bulk_extract", style = "inventory_slot", sprite = "bulk-extract", tooltip = {"mod-gui.bulk-extract"}, tags = tags}
	io_flow.add {type = "sprite-button", name = "mu_reset_filter", style = "inventory_slot", sprite = "utility/reset", tooltip = {"mod-gui.reset-filter"}, tags = tags}

	content_flow.add {type = "sprite-button", name = "mu_no_input_item", style = "inventory_slot", tooltip = {"mod-gui.no-input-item"}, tags = tags}
end

local function build_item_gui(player, entity)
	item_views[player.index] = nil
	local logistic = is_logistic(entity.name)
	local root = player.gui.relative.add {
		type = "frame", name = ITEM_GUI, direction = "vertical",
		anchor = {
			gui = logistic and defines.relative_gui_type.container_gui or defines.relative_gui_type.item_with_inventory_gui,
			position = defines.relative_gui_position.right
		},
		tags = {unit_number = entity.unit_number, logistic = logistic}
	}
	populate_item_gui(root, entity)
	return root
end

local function get_item_unit(player, element)
	local unit_number = element.tags and element.tags.unit_number
	local unit_data = unit_number and storage.units[unit_number]
	if not unit_data then return nil end
	if not item_unit.ensure_valid(unit_data, unit_number) then return nil end
	if not can_access(player, unit_data.entity) then return nil end
	return unit_data, unit_number
end

local function bulk_io(player, element, event)
	local unit_data, unit_number = get_item_unit(player, element)
	if not (unit_data and unit_data.item) then return end
	local inventory = player.get_main_inventory()
	if not inventory then return end

	local item, quality = unit_data.item, unit_data.quality
	local stack_size = unit_data.stack_size
	local count = (event.button == defines.mouse_button_type.right) and stack_size * #inventory or stack_size

	if element.name == "mu_bulk_insert" then
		if unit_data.output_only then return end
		unit_data.count = unit_data.count + inventory.remove {name = item, count = count, quality = quality}
	else
		local unit_inventory = unit_data.inventory
		local available = unit_data.count + unit_inventory.get_item_count {name = item, quality = quality}
		count = math.min(count, available)
		if count == 0 then return end
		local inserted = inventory.insert {name = item, count = count, quality = quality}
		local from_counter = math.min(inserted, unit_data.count)
		unit_data.count = unit_data.count - from_counter
		if inserted > from_counter then
			unit_inventory.remove {name = item, count = inserted - from_counter, quality = quality}
		end
	end

	item_unit.update(unit_data, unit_number, true)
end

local function prime_unit(player, element)
	local unit_data, unit_number = get_item_unit(player, element)
	if not unit_data or unit_data.item then return end -- already locked (another player was faster)
	local stack = player.cursor_stack
	if not (stack and stack.valid_for_read) then return end

	if not shared.is_storable(stack.name) then
		flying_text(player, shared.refusal_text(stack.name))
		return
	end
	-- Locking spills other items from the chest: not allowed while it holds unstorable ones.
	local refused = item_unit.unsafe_item(unit_data)
	if refused then
		flying_text(player, shared.refusal_text(refused))
		return
	end

	local name, quality, count = stack.name, stack.quality.name, stack.count
	stack.clear()
	item_unit.lock(unit_data, name, quality)
	unit_data.count = unit_data.count + count
	item_unit.update(unit_data, unit_number, true)
end

local function reset_filter(player, element)
	local unit_data = get_item_unit(player, element)
	if not (unit_data and unit_data.item) then return end
	if unit_data.count ~= 0 or item_unit.inventory_count(unit_data) ~= 0 then return end
	item_unit.reset(unit_data)
end

local function open_item_gui(player, entity)
	-- A unit placed by a script without an event is registered on first use.
	if not storage.units[entity.unit_number] then item_unit.register(entity) end
	local old = player.gui.relative[ITEM_GUI]
	if old then old.destroy() end
	if not is_logistic(entity.name) then shared.open_inventory(player) end
	update_item_gui(player, build_item_gui(player, entity))
	mark_open(player)
end

---------------------------------------------------------------------------------------------------
-- Fluid units
---------------------------------------------------------------------------------------------------

local function fluid_gui_opened(player, gui)
	return player.opened_gui_type == defines.gui_type.custom and player.opened == gui
end

local function close_fluid_gui(player)
	fluid_views[player.index] = nil
	local gui = player.gui.screen[FLUID_GUI]
	if not gui then return end
	if fluid_gui_opened(player, gui) then player.opened = nil end
	if gui.valid then gui.destroy() end
end

local populate_fluid_gui
local function update_fluid_gui(player, gui, force)
	local unit_data = storage.fluid_units[gui.tags.unit_number]
	if not (unit_data and unit_data.entity.valid) or out_of_reach(player, unit_data.entity) then
		close_fluid_gui(player)
		return
	end
	local entity = unit_data.entity
	if not gui.pds_dock or gui.pds_dock.type ~= "scroll-pane" then
		populate_fluid_gui(gui, entity)
		fluid_views[player.index] = nil
	end
	local view = view_for(fluid_views, player, gui)
	if not unit_data.powersource.valid then
		quantum.invalidate(view.quantum)
		return -- recreated by the next unit update
	end

	local content_flow = gui.pds_dock.form.content_frame.content_flow
	local access = can_access(player, entity)
	local item = unit_data.item
	local proto = item and prototypes.fluid[item]
	local locked = proto ~= nil
	local fluid = entity.get_fluid(1)
	local amount = locked and fluid and fluid.name == item and fluid.amount or 0
	local total = locked and (unit_data.count + amount) or 0

	present(view, "storage", content_flow, "storage_flow", "visible", locked)
	present(view, "temperature_visible", content_flow, "temperature", "visible", locked)
	if locked then
		local flow = content_flow.storage_flow
		present(view, "sprite", flow, "content_sprite", "sprite", "fluid/" .. item)
		present(view, "icon_tip", flow, "content_sprite", "elem_tooltip", {type = "fluid", name = item})
		if view.volume_amount ~= total then
			view.volume_amount, view.volume_text = total, shared.format_fractional(total)
		end
		local amount_text = total < 1000 and view.volume_text or shared.compactify(total)
		present(view, "amount", flow, "current_storage", "caption",
			{"", "[font=default-semibold][color=255,230,192]", proto.localised_name, ":[/color][/font] ", amount_text})
		present(view, "volume_tip", flow, "current_storage", "tooltip", {"pds-quantum.stock-fluid", view.volume_text})
		local temperature = unit_data.temperature or proto.default_temperature
		present(view, "temperature", content_flow, "temperature", "caption", {"mod-gui.fluid-temperature", string.format("%.1f", temperature)})
	end

	present(view, "select", content_flow, "select_flow", "visible", not locked and not fluid)
	present(view, "can_select", content_flow.select_flow, "fmu_fluid_select", "enabled", access)
	present(view, "reset", content_flow, "fmu_reset_fluid", "visible", locked and total <= EPSILON)
	present(view, "can_reset", content_flow, "fmu_reset_fluid", "enabled", access)

	local energy, buffer = update_power_and_status(content_flow, view, unit_data, function()
		if not locked then return {"entity-status.no-input-fluid"}, NOT_WORKING end
	end)
	refresh_quantum(player, gui, view, unit_data, proto, nil, total, fluid, energy, buffer, force)
end

populate_fluid_gui = function(root, entity)
	root.tags = {unit_number = entity.unit_number, fluid = true}
	local content_flow = add_layout(root, entity, true)
	content_flow.add {type = "label", name = "temperature"}

	local tags = {unit_number = entity.unit_number}
	local select_flow = content_flow.add {type = "flow", name = "select_flow", direction = "horizontal"}
	select_flow.style.vertical_align = "center"
	select_flow.add {
		type = "choose-elem-button",
		name = "fmu_fluid_select",
		elem_type = "fluid",
		elem_filters = {{filter = "hidden", invert = true}},
		tooltip = {"mod-gui.select-fluid"},
		tags = tags
	}
	select_flow.add {type = "label", caption = {"mod-gui.select-fluid"}}

	content_flow.add {type = "sprite-button", name = "fmu_reset_fluid", style = "inventory_slot", sprite = "utility/reset", tooltip = {"mod-gui.reset-fluid"}, tags = tags}
end

local function build_fluid_gui(player, entity)
	fluid_views[player.index] = nil
	local root = player.gui.screen.add {type = "frame", name = FLUID_GUI, direction = "vertical"}
	populate_fluid_gui(root, entity)
	root.auto_center = true
	player.opened = root
	return root
end

local function get_fluid_unit(player, element)
	local unit_number = element.tags and element.tags.unit_number
	local unit_data = unit_number and storage.fluid_units[unit_number]
	if not unit_data then return nil end
	if not fluid_unit.ensure_valid(unit_data, unit_number) then return nil end
	if not can_access(player, unit_data.entity) then return nil end
	return unit_data, unit_number
end

local function reset_fluid(player, element)
	local unit_data = get_fluid_unit(player, element)
	if not (unit_data and unit_data.item and unit_data.count <= EPSILON) then return end
	local amount = fluid_unit.buffer(unit_data)
	if amount > EPSILON then return end
	if amount > 0 then unit_data.entity.extract_fluid {name = unit_data.item, amount = amount} end -- Factorio 2.1: remove_fluid{} renamed
	fluid_unit.reset(unit_data)
end

local function open_fluid_gui(player, entity)
	-- A unit placed by a script without an event is registered on first use.
	if not storage.fluid_units[entity.unit_number] then fluid_unit.register(entity) end
	local old = player.gui.screen[FLUID_GUI]
	if old then old.destroy() end
	update_fluid_gui(player, build_fluid_gui(player, entity))
	mark_open(player)
end

---------------------------------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------------------------------

-- Refreshes the windows of one player; false when none is left.
local function refresh_player(player)
	local item_gui = player.gui.relative[ITEM_GUI]
	if item_gui then
		if item_gui_still_open(player, item_gui) then update_item_gui(player, item_gui) else item_gui.destroy() end
	end
	local fluid_gui = player.gui.screen[FLUID_GUI]
	if fluid_gui then
		if fluid_gui_opened(player, fluid_gui) then
			update_fluid_gui(player, fluid_gui)
		else
			fluid_gui.destroy() -- left over, e.g. after loading a save
		end
	end
	local item_open, fluid_open = item_gui ~= nil and item_gui.valid, fluid_gui ~= nil and fluid_gui.valid
	if not item_open then item_views[player.index] = nil end
	if not fluid_open then fluid_views[player.index] = nil end
	return item_open or fluid_open
end

local function active_gui(player)
	local gui = player.gui.relative[ITEM_GUI]
	if gui and item_gui_still_open(player, gui) then return gui, update_item_gui, item_views[player.index] end
	gui = player.gui.screen[FLUID_GUI]
	if gui and fluid_gui_opened(player, gui) then return gui, update_fluid_gui, fluid_views[player.index] end
end

local function refresh_after_click(player)
	local gui, update = active_gui(player)
	if gui then update(player, gui, true) end
end

on_refresh_tick = function()
	local open_guis = storage.open_guis
	for player_index in pairs(open_guis) do
		local player = game.get_player(player_index)
		if not (player and player.connected and refresh_player(player)) then
			if player then
				close_item_gui(player)
				close_fluid_gui(player)
			end
			open_guis[player_index] = nil
		end
	end
	if not next(open_guis) then sync_refresh_handler() end
end

local click_handlers = {
	mu_bulk_insert = bulk_io,
	mu_bulk_extract = bulk_io,
	mu_no_input_item = prime_unit,
	mu_reset_filter = reset_filter,
	fmu_reset_fluid = reset_fluid,
}

function M.on_gui_click(event)
	local element = event.element
	if not (element and element.valid) then return end
	local handler = click_handlers[element.name]
	local toggle = element.name == quantum.toggle_name
	if not (handler or toggle) or element.get_mod() ~= script.mod_name then return end
	local player = game.get_player(event.player_index)
	if toggle then
		local root, update, view = active_gui(player)
		if root and root.pds_dock and view and view.quantum and quantum.toggle(player, root, view.quantum, element) then
			update(player, root, true)
		end
		return
	end
	handler(player, element, event)
	refresh_after_click(player)
end

function M.on_gui_selection_state_changed(event)
	local element = event.element
	if not (element and element.valid and element.name == quantum.select_name and element.get_mod() == script.mod_name) then return end
	local player = game.get_player(event.player_index)
	local root, update = active_gui(player)
	if root and root.pds_dock and quantum.select(player, root, element) then update(player, root, true) end
end

function M.on_display_changed(event)
	local player = game.get_player(event.player_index)
	local root, update, view = active_gui(player)
	if view and view.quantum then view.quantum.ready = false end
	if root then update(player, root, true) end
end

function M.on_gui_elem_changed(event)
	local element = event.element
	if not (element and element.valid and element.name == "fmu_fluid_select") then return end
	if element.get_mod() ~= script.mod_name then return end
	local player = game.get_player(event.player_index)
	local fluid = element.elem_value
	local unit_data, unit_number = get_fluid_unit(player, element)
	if fluid and unit_data and not unit_data.item and unit_data.entity.get_fluid(1) == nil and prototypes.fluid[fluid] then
		fluid_unit.lock(unit_data, fluid)
		fluid_unit.update(unit_data, unit_number, true)
	end
	element.elem_value = nil
	refresh_after_click(player)
end

function M.on_gui_opened(event)
	if event.gui_type ~= defines.gui_type.entity then return end
	local entity = event.entity
	if not (entity and entity.valid) then return end
	local name = entity.name
	if variants.variants[name] then
		open_item_gui(game.get_player(event.player_index), entity)
	elseif name == fluid_unit.name then
		open_fluid_gui(game.get_player(event.player_index), entity)
	end
end

function M.on_gui_closed(event)
	local player = game.get_player(event.player_index)
	local gui_type = event.gui_type
	if gui_type == defines.gui_type.custom then
		local element = event.element
		if element and element.valid and element == player.gui.screen[FLUID_GUI] then element.destroy() end
		return
	end
	local gui = player.gui.relative[ITEM_GUI]
	if not gui then return end
	if gui_type == defines.gui_type.item then
		if not gui.tags.logistic and owned_stack(player, event.item) then gui.destroy() end
	elseif gui_type == defines.gui_type.entity then
		local entity = event.entity
		if gui.tags.logistic and entity and entity.valid and entity.unit_number == gui.tags.unit_number then gui.destroy() end
	end
end

function M.on_player_changed_surface(event)
	local player = game.get_player(event.player_index)
	if player.gui.relative[ITEM_GUI] then close_item_gui(player) end
	close_fluid_gui(player)
end

function M.on_player_removed(event)
	item_views[event.player_index], fluid_views[event.player_index] = nil, nil
	quantum.forget_player(event.player_index)
	storage.open_guis[event.player_index] = nil
	sync_refresh_handler()
end

return M
