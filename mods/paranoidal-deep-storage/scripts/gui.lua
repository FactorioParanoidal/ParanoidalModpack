-- Windows of the item and the fluid memory units.
--
-- Plain units use one screen frame with a native player-inventory widget and the common detail pane.
-- Logistic units retain the native requests/filter window and attach the same pane beside it.
-- Fluid units use the same screen shell, without an item inventory.
--
-- The windows are refreshed every 2 ticks only while one is open: storage.open_guis lists the players with a
-- window, the tick handler is registered while the list is not empty (and re-registered in on_load).

local shared = require "scripts.shared"
local item_unit = require "scripts.item-unit"
local fluid_unit = require "scripts.fluid-unit"
local variants = require "scripts.variants"
local quantum = require "scripts.quantum.panel"
local reading = require "scripts.amount"
local stock_gui = require "scripts.stock-gui"
local tiers = require "scripts.quality-stock"
local quality_gui = require "scripts.quality-gui"
local telemetry_gui = require "scripts.telemetry-gui"
local archive = require "scripts.archive"
local archive_gui = require "scripts.archive-gui"
local layout = require "scripts.gui-layout"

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
	return string.format("%.2f", energy * 60 / 1000000)
end

local function item_root(player)
	return player.gui.screen[ITEM_GUI] or player.gui.relative[ITEM_GUI]
end

-- A character outside reach also loses the window. Other controllers can keep it open,
-- but only god/editor may modify the contents. Actions query this again at click time.
local function can_access(player, entity)
	local controller = player.controller_type
	if controller == defines.controllers.character then
		local reachable = player.can_reach_entity(entity)
		return reachable, not reachable
	end
	return controller == defines.controllers.god or controller == defines.controllers.editor, false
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
		local body = layout.body(gui)
		view = {id = id, body = body, snapshot = {}, telemetry = {body=body.observations}}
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

-- Share only reads from this traversal, never across ticks or with a click. An
-- individual view reuses its own scratch table; no snapshot is kept as authority.
local function read_unit(view, unit, is_fluid, pass)
	if pass and pass[unit] then return pass[unit] end
	local source = unit.powersource
	if not (source and source.valid) then return nil end
	local s = view.snapshot
	local item, entity = unit.item, unit.entity
	if not is_fluid and not (unit.inventory and unit.inventory.valid) then
		unit.inventory = entity.get_inventory(defines.inventory.chest)
		if not unit.inventory and not unit.archive_job then return nil end
	end
	local proto = item and (is_fluid and prototypes.fluid or prototypes.item)[item]
	local in_tank = is_fluid and entity.get_fluid(1) or nil
	s.item, s.proto, s.is_fluid = item, proto, is_fluid
	s.count, s.in_tank, s.quality = unit.count, in_tank, unit.quality
	s.tiers = unit.multi and tiers.read(unit, true)
	if s.tiers then s.quality = nil end
	s.physical = not proto and 0 or (s.tiers and s.tiers.physical) or
		(is_fluid and (in_tank and in_tank.name == item and in_tank.amount or 0) or item_unit.inventory_count(unit))
	if not proto then s.total, s.low = 0, nil
	elseif is_fluid then s.total, s.low = reading.volume(s.count, s.physical, unit.residual)
	else s.total, s.low = reading.items(s.count, s.physical) end
	s.temperature = is_fluid and proto and fluid_unit.observed_temperature(unit, s.total, in_tank and in_tank.name == item and in_tank.temperature or nil) or nil
	s.energy, s.buffer, s.marked = source.energy, source.electric_buffer_size, entity.to_be_deconstructed()
	s.empty, s.refused, s.archive_physical = nil, nil, nil
	if pass then pass[unit] = s end
	return s
end

local function item_empty(unit, snapshot)
	if snapshot.empty == nil then snapshot.empty = unit.inventory.is_empty() end
	return snapshot.empty
end

-- Between two inputs that printed the same hundredth, every intermediate value
-- prints identically. Let the original formatter decide both endpoints, even at ties.
local function supply_text(view, energy)
	if view.energy_lo and energy >= view.energy_lo and energy <= view.energy_hi then return view.energy_text end
	local text = energy == view.limit_raw and view.limit_text or format_energy(energy)
	if view.energy_text ~= text then
		view.energy_text, view.energy_lo, view.energy_hi = text, energy, energy
	elseif energy < view.energy_lo then view.energy_lo = energy
	else view.energy_hi = energy end
	return text
end

local function read_refusal(view, unit, s)
	local inventory, index = unit.inventory, view.refused_index
	-- The index is only a hint. Prove the same refused name is still alone in
	-- this inventory (include filtered and barred slots); never guess among two names.
	if index and view.status_key == "refused" then
		local size = #inventory
		if index <= size then
			local stack = inventory[index]
			if stack.valid_for_read and stack.name == view.status_detail and not shared.storable_stack(stack)
				and inventory.count_empty_stacks(true, true) == size - 1 then
				s.empty, s.refused = false, view.status_detail
				return
			end
		end
	end
	view.refused_index = nil
	if view.status_key == "refused" or not item_empty(unit, s) then
		local contents = inventory.get_contents()
		s.empty = not contents[1]
		s.refused = item_unit.unsafe_item(unit, s) or false
		if s.refused and not contents[2] and contents[1].count == 1 then
			local _, slot = inventory.find_item_stack{ name=s.refused, quality=contents[1].quality }
			view.refused_index = slot
		end
	else s.refused = false end
end

local function display_power(unit, s)
	local job = unit.archive_job
	if not job then return s.energy, s.buffer end
	local ordinary = unit.power or 0
	return math.min(ordinary, s.energy) + (job.received or 0), ordinary + (job.report_need or job.need)
end

local function update_power_and_status(content_flow, view, unit, s)
	local energy, buffer = display_power(unit, s)
	local marked = s.marked
	if view.energy ~= energy or view.buffer ~= buffer or view.marked ~= marked then
		local electric_flow = content_flow.electric_flow
		present(view, "fill", electric_flow, "electricity", "value", buffer > 0 and math.min(1, energy / buffer) or 0)
		if marked then
			present(view, "power", electric_flow, "consumption", "caption", "")
		else
			if view.limit_raw ~= buffer then view.limit_raw, view.limit_text = buffer, format_energy(buffer) end
			local supply = supply_text(view, energy)
			if view.marked ~= marked or view.left_text ~= supply or view.right_text ~= view.limit_text then
				present(view, "power", electric_flow, "consumption", "caption", {"pds-interface.power", supply, view.limit_text})
				view.left_text, view.right_text = supply, view.limit_text
			end
		end
		view.energy, view.buffer, view.marked = energy, buffer, marked
	end
	local factor = shared.unit_quality_factor(unit)
	local job, cold = unit.archive_job, unit.archive and unit.archive.reference
	if view.factor ~= factor or view.ordinary ~= unit.power or view.job ~= job or view.cold ~= cold then
		local tip = {"", {"pds-quantum.power-tip"}}
		if factor < 1 then tip[#tip+1]={"", "\n", {"mod-gui.quality-power-discount", math.floor((1-factor)*100+0.5)}} end
		if job then
			tip[#tip+1]={"", "\n", {"pds-interface.work-load", format_energy(unit.power or 0)}}
		elseif cold then
			local standby=cold*.1
			tip[#tip+1]={"", "\n", {"pds-interface.standby",format_energy(math.max(0,(unit.power or 0)-standby)),format_energy(standby)}}
		end
		present(view, "discount", content_flow.electric_flow, "consumption", "tooltip",tip)
		view.factor,view.ordinary,view.job,view.cold=factor,unit.power,job,cold
	end

	local key, icon, detail
	if unit.archive_job then key, icon = "pds-archive-working", YELLOW
	elseif marked then key, icon = "marked-for-deconstruction", NOT_WORKING
	elseif unit.filter_blocked then key, icon = "pds-filter-blocked", NOT_WORKING
	elseif not s.is_fluid and s.proto and shared.item_room(unit) <= s.physical then key, icon = "pds-count-limit", YELLOW
	elseif energy == 0 then key, icon = "no-power", NOT_WORKING
	elseif not s.proto then
		key, icon = s.is_fluid and "no-input-fluid" or "no-input-item", NOT_WORKING
		if not s.is_fluid then
			if s.refused == nil then read_refusal(view, unit, s) end
			if s.refused then key, detail = "refused", s.refused end
		end
	elseif unit.output_only then key, icon, detail = "output-only", YELLOW, s.item
	elseif energy < buffer * 0.9 then key, icon = "low-power", YELLOW
	else key, icon = "working", WORKING end
	if view.status_key ~= key or view.status_detail ~= detail then
		local caption = key == "refused" and shared.refusal_text(detail) or
			{"entity-status." .. key, detail and view.item_name or nil}
		local status_flow = content_flow.status_flow
		present(view, "status", status_flow, "status_text", "caption", caption)
		present(view, "status_icon", status_flow, "status_sprite", "sprite", icon)
		view.status_key, view.status_detail = key, detail
	end
end

local function finish_layout(body, fluid)
	if not fluid then body.add{type="flow", name="archive_mount", direction="vertical"} end
	body.add{type="flow", name="observations", direction="vertical"}
	body.add{type="flow", name="quantum_mount", direction="vertical"}
end

local function refresh_quantum(player, root, view, unit_data, s, force, pass)
	if not view.quantum then view.quantum = {} end
	local q = view.quantum
	if not q.ready then quantum.layout(player, root, q) end
	local tick = game.tick
	if q.track and q.track.archive_epoch ~= unit_data.archive_epoch then
		-- Moving stock across the archive boundary is not a logistics impulse.
		quantum.invalidate(player, root, q)
		q.draw = nil
	end
	if quantum.due(q, tick, force, s) then
		local sample = q.sample or {}
		q.sample = sample
		sample.prototype, sample.quality, sample.amount, sample.fluid = s.proto, s.quality, s.total, s.is_fluid
		sample.low = s.low
		sample.pending = not s.proto and (s.item ~= nil or
			(s.is_fluid and s.in_tank ~= nil) or (not s.is_fluid and not item_empty(unit_data, s)))
		local delivered, demand = display_power(unit_data, s)
		sample.watts = (unit_data.archive_job and demand or unit_data.power or demand) * 60
		sample.charge = demand > 0 and math.max(0, math.min(1, delivered / demand)) or 0
		quantum.render(player, root, q, sample, tick, pass)
		q.track.archive_epoch = unit_data.archive_epoch
	end
	telemetry_gui.update_rate(view.telemetry, q.track, s.is_fluid, present)
end

-- Open window bookkeeping and the conditional refresh handler.
local on_refresh_tick
local function sync_refresh_handler()
	script.on_nth_tick(2, next(storage.open_guis) and on_refresh_tick or nil)
end

local function mark_open(player, pending)
	local was_empty = not next(storage.open_guis)
	storage.open_guis[player.index] = pending or true
	if was_empty then sync_refresh_handler() end
end

local function destroy_view(views, player, gui)
	views[player.index] = nil
	quantum.end_view(player.index, gui.index)
	gui.destroy()
end

local function untrack_closed(player)
	local pending = storage.open_guis[player.index]
	if pending and pending ~= true and pending.valid and player.opened == pending then return end
	if not item_root(player) and not player.gui.screen[FLUID_GUI] and storage.open_guis[player.index] then
		quantum.end_view(player.index)
		storage.open_guis[player.index] = nil
		if not next(storage.open_guis) then sync_refresh_handler() end
	end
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
	if gui.tags.screen then return player.opened_gui_type == defines.gui_type.custom and player.opened == gui end
	if not gui.tags.logistic then
		return player.opened_gui_type == defines.gui_type.item and owned_stack(player, player.opened)
	end
	if player.opened_gui_type ~= defines.gui_type.entity then return false end
	local opened = player.opened
	return opened ~= nil and opened.valid and opened.unit_number == gui.tags.unit_number
end

local function close_item_gui(player)
	item_views[player.index] = nil
	local gui = item_root(player)
	if not gui then return end
	local owns_focus = item_gui_still_open(player, gui)
	if owns_focus then player.opened = nil end
	if gui.valid then destroy_view(item_views, player, gui) end
end

local reset_width = 32
local populate_item_gui
local function update_item_gui(player, gui, force, pass)
	local unit_data = storage.units[gui.tags.unit_number]
	if not (unit_data and unit_data.entity.valid) then close_item_gui(player); return end
	local entity = unit_data.entity
	local access, too_far = can_access(player, entity)
	if too_far then close_item_gui(player); return end
	if not layout.current(gui) then
		populate_item_gui(gui, entity, player)
		item_views[player.index] = nil
	end
	local view = view_for(item_views, player, gui)
	local s = read_unit(view, unit_data, false, pass)
	if not s then quantum.invalidate(player, gui, view.quantum); return end
	local content_flow = view.body
	local bag = gui.content.player_bag
	if bag then
		local grid, inventory = bag.slots.player_inventory, player.get_main_inventory()
		if grid.inventory ~= inventory then grid.inventory = inventory end
		if grid.enabled ~= access then grid.enabled = access end
	end
	local item, quality, proto, total = s.item, s.quality, s.proto, s.total
	local locked = proto ~= nil
	local own = access and player.force == entity.force
	local selected = quality_gui.update(gui, view, unit_data, s, own, present)

	-- The plain screen has no native chest grid. Offer a lossless way out of
	-- a blocked buffer, without scanning every slot on each GUI refresh.
	if content_flow.mu_recover_buffer then
		if force or not view.recover_tick or game.tick - view.recover_tick >= 15 or view.recover_item ~= item
			or view.recover_quality ~= quality or view.recover_epoch ~= unit_data.archive_epoch then
			local conflict = false
			if not unit_data.archive_job then
				if locked then
					if s.tiers then conflict = s.tiers.foreign
					else conflict = unit_data.inventory.get_item_count() > s.physical end
					if not conflict and s.physical > 0 then conflict = item_unit.unsafe_item(unit_data, s) ~= nil end
				else
					if s.refused == nil then read_refusal(view, unit_data, s) end
					conflict = not not s.refused
				end
			end
			present(view,"recover",content_flow,"mu_recover_buffer","visible",conflict)
			view.recover_tick, view.recover_item = game.tick, item
			view.recover_quality, view.recover_epoch = quality, unit_data.archive_epoch
		end
		present(view,"can_recover",content_flow,"mu_recover_buffer","enabled",access and not unit_data.archive_job and player.force == entity.force)
	end
	present(view, "storage", content_flow, "storage_flow", "visible", locked)
	present(view, "io", content_flow, "io_flow", "visible", locked)
	present(view, "no_input", content_flow, "mu_no_input_item", "visible", not locked)
	present(view, "can_select", content_flow, "mu_no_input_item", "enabled", access)

	if locked then
		stock_gui.update(view, content_flow.storage_flow, unit_data, s, present)

		local io_flow = content_flow.io_flow
		local free = not unit_data.archive_job
		present(view, "insert", io_flow, "mu_bulk_insert", "enabled", access and free and not unit_data.output_only and shared.item_room(unit_data) > s.physical)
		present(view, "extract", io_flow, "mu_bulk_extract", "enabled", access and free)
		local reset = total == 0 and not unit_data.archive_guard and item_empty(unit_data, s)
		if view.reset ~= reset then
			local width = layout.action_width - (reset and (reset_width+layout.action_gap)/2 or 0)
			io_flow.mu_bulk_insert.style.width = width
			io_flow.mu_bulk_extract.style.width = width
		end
		present(view, "reset", io_flow, "mu_reset_filter", "visible", reset)
		present(view, "can_reset", io_flow, "mu_reset_filter", "enabled", access)
	end

	update_power_and_status(content_flow, view, unit_data, s)
	archive_gui.update(view, content_flow.archive_mount, unit_data, s, game.tick, own, present, selected)
	telemetry_gui.update(view.telemetry, unit_data, s, game.tick, present)
	refresh_quantum(player, gui, view, unit_data, s, force, pass)
end

populate_item_gui = function(root, entity, player)
	local body = layout.build(player,root,entity,false)
	local tags = {unit_number=entity.unit_number}
	quality_gui.build(body)
	local io = body.add{type="flow", name="io_flow", direction="horizontal"}
	io.style.horizontal_spacing, io.style.vertical_align = layout.action_gap, "center"
	for _,action in ipairs({"insert","extract"}) do
		io.add{type="button", name="mu_bulk_"..action, mouse_button_filter={"left","right"}, caption={"", "[img=bulk-"..action.."] ", {"pds-interface."..action}},
			tooltip={"pds-interface."..action.."-tip"}, tags=tags}.style.size = {layout.action_width,layout.action_height}
	end
	io.add{type="sprite-button", name="mu_reset_filter", style="tool_button", sprite="utility/reset",
		tooltip={"mod-gui.reset-filter"}, tags=tags, mouse_button_filter={"left"}}.style.size = {reset_width,layout.action_height}
	body.add{type="button", name="mu_no_input_item", caption={"pds-interface.assign"},
		tooltip={"mod-gui.no-input-item"}, tags=tags, mouse_button_filter={"left"}}.style.width = layout.width
	if root.tags.screen then
		body.add{type="button", name="mu_recover_buffer", caption={"pds-interface.recover"}, tooltip={"pds-interface.recover-tip"},
			tags=tags, visible=false, mouse_button_filter={"left"}}.style.width = layout.width
	end
	finish_layout(body,false)
end

-- Assigning opened can synchronously hand focus to a different target or
-- retire this very frame. Only the surviving owner may update the view.
local function focus_screen(player, root, views)
	player.opened = root
	if not root.valid then return end
	if player.opened ~= root then destroy_view(views, player, root); return end
	root.force_auto_center()
	return root
end

local function build_item_gui(player, entity)
	item_views[player.index] = nil
	local logistic = is_logistic(entity.name)
	local parent = logistic and player.gui.relative or player.gui.screen
	local root = parent.add{type="frame", name=ITEM_GUI, direction="vertical",
		anchor=logistic and {gui=defines.relative_gui_type.container_gui, position=defines.relative_gui_position.right} or nil,
		tags={unit_number=entity.unit_number, logistic=logistic, screen=not logistic}}
	populate_item_gui(root,entity,player)
	if not logistic then return focus_screen(player, root, item_views) end
	return root
end

local function get_item_unit(player, element)
	local unit_number = element.tags and element.tags.unit_number
	local unit_data = unit_number and storage.units[unit_number]
	if not unit_data then return nil end
	local root = item_root(player)
	if not root or not item_gui_still_open(player, root) then return nil end
	local tags = root.tags
	if tags.unit_number ~= unit_number or not quality_gui.current(tags, unit_data) then return nil end
	if not item_unit.ensure_valid(unit_data, unit_number) then return nil end
	if not can_access(player, unit_data.entity) then return nil end
	return unit_data, unit_number, root
end

local function bulk_io(player, element, event)
	local unit_data, unit_number, root = get_item_unit(player, element)
	if not (unit_data and unit_data.item) or unit_data.archive_job then return end
	if event.button ~= defines.mouse_button_type.left and event.button ~= defines.mouse_button_type.right then return end
	local inventory = player.get_main_inventory()
	if not inventory then return end

	local item, quality = unit_data.item, quality_gui.selected(root, unit_data)
	if not quality or not prototypes.quality[quality] then return end
	local function balance() return unit_data.multi and (unit_data.multi.stock[quality] or 0) or unit_data.count end
	local function credit(delta)
		if unit_data.multi then tiers.credit(unit_data, quality, delta)
		else unit_data.count = unit_data.count + delta end
	end
	local stack_size = unit_data.stack_size
	local all = event.button == defines.mouse_button_type.right
	local count = all and math.min(4294967295, stack_size * #inventory) or stack_size

	if element.name == "mu_bulk_insert" then
		if unit_data.output_only then return end
		local room = shared.item_room(unit_data) - item_unit.inventory_count(unit_data)
		if room <= 0 then return end
		credit(shared.move_storable(inventory, item, quality, math.min(count, room)))
	elseif not unit_data.output_only then
		-- Numeric stock first. Wear in the physical buffer is kept for native recovery.
		local bank = math.min(count, balance())
		local taken = bank > 0 and inventory.insert{name=item, quality=quality, count=bank} or 0
		credit(-taken)
		if taken == bank and count > taken then
			shared.move_storable(unit_data.inventory, item, quality, count - taken, inventory)
		end
	else
		-- Only the legacy deep balance is numeric. Move real output-only stacks
		-- natively: recreating them by name would discard their contents.
		local filter = {name=item, quality=quality}
		local moved = 0
		if all then moved = inventory.transfer_from_inventory(unit_data.inventory, filter)
		else
			local stack = unit_data.inventory.find_item_stack(filter)
			if stack then moved = inventory.transfer_from_stack(stack) end
		end
		local bank = math.min(count - moved, balance())
		if bank > 0 then credit(-inventory.insert{name=item, quality=quality, count=bank}) end
	end

	item_unit.update(unit_data, unit_number, true)
end

local function recover_buffer(player, element)
	local unit = get_item_unit(player, element)
	local bag = player.get_main_inventory()
	if not (unit and bag and unit.entity.force == player.force) or unit.archive_job then return end
	local changed = false
	for i = 1, #unit.inventory do
		local stack = unit.inventory[i]
		if stack.valid_for_read then
			local matched=unit.item and stack.name==unit.item and (unit.multi or stack.quality.name==unit.quality)
			if (unit.item and not matched) or not shared.storable_stack(stack) then
				local moved=bag.transfer_from_stack(stack)
				if matched and moved>0 then changed=true end
			end
		end
	end
	if changed then item_unit.recovered(unit) end
end

local function prime_unit(player, element)
	local unit_data, unit_number = get_item_unit(player, element)
	if not unit_data or unit_data.item then return end -- already locked (another player was faster)
	local stack = player.cursor_stack
	if not (stack and stack.valid_for_read) then return end

	if not shared.storable_stack(stack) then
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
	if count > shared.item_room(unit_data) then return end
	item_unit.lock(unit_data, name, quality)
	stack.clear()
	if unit_data.multi then tiers.credit(unit_data, quality, count)
	else unit_data.count = unit_data.count + count end
	item_unit.update(unit_data, unit_number, true)
end

local function reset_filter(player, element)
	local unit_data = get_item_unit(player, element)
	if not (unit_data and unit_data.item) or unit_data.archive_guard then return end
	if unit_data.count ~= 0 or not unit_data.inventory.is_empty() then return end
	item_unit.reset(unit_data)
end

local function open_item_gui(player, entity)
	-- A unit placed by a script without an event is registered on first use.
	if not storage.units[entity.unit_number] then item_unit.register(entity) end
	local old = item_root(player)
	if old then destroy_view(item_views, player, old) end
	local root = build_item_gui(player, entity)
	if not root then return end
	update_item_gui(player, root)
	if root.valid then mark_open(player) end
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
	quantum.end_view(player.index, gui.index)
	if fluid_gui_opened(player, gui) then player.opened = nil end
	if gui.valid then gui.destroy() end
end

local populate_fluid_gui
local function update_fluid_gui(player, gui, force, pass)
	local unit_data = storage.fluid_units[gui.tags.unit_number]
	if not (unit_data and unit_data.entity.valid) then close_fluid_gui(player); return end
	local entity = unit_data.entity
	local access, too_far = can_access(player, entity)
	if too_far then close_fluid_gui(player); return end
	if not layout.current(gui) then
		populate_fluid_gui(gui, entity, player)
		fluid_views[player.index] = nil
	end
	local view = view_for(fluid_views, player, gui)
	local s = read_unit(view, unit_data, true, pass)
	if not s then quantum.invalidate(player, gui, view.quantum); return end
	local content_flow = view.body
	local locked, total = s.proto ~= nil, s.total

	present(view, "storage", content_flow, "storage_flow", "visible", locked)
	if locked then stock_gui.update(view, content_flow.storage_flow, unit_data, s, present) end

	present(view, "select", content_flow, "select_flow", "visible", not locked and not s.in_tank)
	present(view, "can_select", content_flow.select_flow, "fmu_fluid_select", "enabled", access)
	present(view, "reset", content_flow, "fmu_reset_fluid", "visible", locked and total <= EPSILON)
	present(view, "can_reset", content_flow, "fmu_reset_fluid", "enabled", access)

	update_power_and_status(content_flow, view, unit_data, s)
	telemetry_gui.update(view.telemetry, unit_data, s, game.tick, present)
	refresh_quantum(player, gui, view, unit_data, s, force, pass)
end

populate_fluid_gui = function(root, entity, player)
	local tags = root.tags
	tags.unit_number, tags.fluid, tags.screen = entity.unit_number, true, true
	root.tags = tags
	local content_flow = layout.build(player,root,entity,true)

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
	layout.label(select_flow,"hint",{"mod-gui.select-fluid"},layout.width-48)

	content_flow.add {type = "sprite-button", name = "fmu_reset_fluid", style = "tool_button", sprite = "utility/reset", tooltip = {"mod-gui.reset-fluid"}, tags = tags}
	finish_layout(content_flow,true)
end

local function build_fluid_gui(player, entity)
	fluid_views[player.index] = nil
	local root = player.gui.screen.add {type = "frame", name = FLUID_GUI, direction = "vertical"}
	populate_fluid_gui(root, entity, player)
	return focus_screen(player, root, fluid_views)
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
	if old then destroy_view(fluid_views, player, old) end
	local root = build_fluid_gui(player, entity)
	if not root then return end
	update_fluid_gui(player, root)
	if root.valid then mark_open(player) end
end

---------------------------------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------------------------------

-- Refreshes the windows of one player; false when none is left.
local function refresh_player(player, pass)
	local pending = storage.open_guis[player.index]
	if pending and pending ~= true then
		storage.open_guis[player.index] = true
		if pending.valid and player.opened_gui_type == defines.gui_type.entity and player.opened == pending then
			local _, too_far = can_access(player, pending)
			if not too_far then
				if pending.name == fluid_unit.name then open_fluid_gui(player,pending) else open_item_gui(player,pending) end
			end
		end
	end
	local item_gui = item_root(player)
	if item_gui then
		if item_gui_still_open(player, item_gui) then
			if not item_gui.tags.screen and not item_gui.tags.logistic then
				-- Upgrade only our old dummy-item view; do not hijack a different window.
				local unit=storage.units[item_gui.tags.unit_number]
				if unit and unit.entity.valid then open_item_gui(player,unit.entity); item_gui=item_root(player)
				else destroy_view(item_views,player,item_gui) end
			else update_item_gui(player,item_gui,nil,pass) end
		else destroy_view(item_views, player, item_gui) end
	end
	local fluid_gui = player.gui.screen[FLUID_GUI]
	if fluid_gui then
		if fluid_gui_opened(player, fluid_gui) then update_fluid_gui(player, fluid_gui, nil, pass)
		else destroy_view(fluid_views, player, fluid_gui) end
	end
	local item_open, fluid_open = item_gui ~= nil and item_gui.valid, fluid_gui ~= nil and fluid_gui.valid
	if not item_open then item_views[player.index] = nil end
	if not fluid_open then fluid_views[player.index] = nil end
	-- A nested open can defer adoption of a second, not yet registered body.
	local next_target = storage.open_guis[player.index]
	return item_open or fluid_open or (next_target and next_target ~= true and next_target.valid and player.opened == next_target)
end

local function active_gui(player)
	local gui = item_root(player)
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
	local first = next(open_guis)
	local pass = first and next(open_guis, first) and {} or nil
	for player_index in pairs(open_guis) do
		local player = game.get_player(player_index)
		if not (player and player.connected and refresh_player(player, pass)) then
			if player then
				close_item_gui(player)
				close_fluid_gui(player)
			end
			quantum.end_view(player_index)
			open_guis[player_index] = nil
		end
	end
	if not next(open_guis) then sync_refresh_handler() end
end

local function archive_form(player, element)
	local root, _, view = active_gui(player)
	if not (root and not root.tags.fluid and layout.current(root) and root.tags.unit_number == element.tags.unit_number) then return end
	local unit = get_item_unit(player, element)
	view = view or view_for(item_views,player,root)
	local box = view.body.archive_mount.pds_archive
	if unit and box and unit.entity.force == player.force then return unit, box, view end
end

local function archive_action(player, element)
	local unit, box, view = archive_form(player, element)
	if not (unit and element.parent == box.actions) then return end
	if not archive_gui.same_epoch(box, unit) then
		-- A job may have started and ended (or been replaced) between two
		-- refreshes. Do not confirm an old offer or cancel a different job.
		archive_gui.set_offer(box,unit,nil); view.archive_dirty = true
		return
	end
	local name, offer = element.name, archive_gui.offer(box,unit)
	if name == "pds_archive_offer" or name == "pds_archive_unpack" then
		if not unit.archive_job then archive_gui.set_offer(box,unit,name == "pds_archive_offer" and "pack" or "unpack") end
	elseif name == "pds_archive_dismiss" then
		archive_gui.set_offer(box,unit,nil)
	elseif name == "pds_archive_cancel" then
		archive.cancel(unit)
	elseif offer then
		-- Confirm the current physical and deep stock of the offered material.
		local ok, why = archive.start(unit, offer, box.tags.quality)
		if ok then archive_gui.set_offer(box,unit,nil) else flying_text(player, {"pds-archive."..why}) end
	end
	view.archive_dirty = true
end

local function auto_access(player, element)
	local unit, box, view = archive_form(player, element)
	if unit and box.automation and archive.auto_unlocked(unit.entity.force) then
		return unit, box.automation, view
	end
end

local function apply_auto(player, element)
	local unit, auto, view = auto_access(player, element)
	if not (unit and element.parent == auto.threshold and auto.threshold.visible) then return end
	local row, config = auto.threshold, unit.archive_auto
	local text, scale = row.pds_archive_threshold.text, row.units.selected_index
	if not (config and config.enabled) or archive_gui.editor_stale(row, config) then
		archive_gui.sync_editor(row, config, false, true)
		view.archive_dirty = true
		flying_text(player, {"pds-archive.auto-changed"})
	elseif archive.set_auto_threshold(unit, text, scale) then
		archive_gui.sync_editor(row, unit.archive_auto, true)
		view.archive_dirty = true
	else flying_text(player, {"pds-archive.bad-threshold"}) end
end

local click_handlers = {
	mu_bulk_insert = bulk_io,
	mu_bulk_extract = bulk_io,
	mu_no_input_item = prime_unit,
	mu_recover_buffer = recover_buffer,
	mu_reset_filter = reset_filter,
	fmu_reset_fluid = reset_fluid,
	pds_archive_offer = archive_action,
	pds_archive_unpack = archive_action,
	pds_archive_confirm = archive_action,
	pds_archive_dismiss = archive_action,
	pds_archive_cancel = archive_action,
	pds_archive_apply = apply_auto,
}

-- A structural rebuild keeps unsaved threshold input and the same observation owner.
local function rebuild(player, root, update)
	local fluid = root.tags.fluid
	local unit = (fluid and storage.fluid_units or storage.units)[root.tags.unit_number]
	if not (unit and unit.entity.valid) then return end
	local views = fluid and fluid_views or item_views
	local body = layout.current(root) and layout.body(root)
	local auto = body and body.archive_mount and body.archive_mount.pds_archive
	local offer = auto and archive_gui.offer(auto,unit)
	local intent = offer and auto.tags
	local editor = auto and auto.automation.threshold
	local text, scale, seen
	if editor and archive_gui.editor_dirty(editor) then text, scale, seen = editor.pds_archive_threshold.text, editor.units.selected_index, editor.tags end
	if fluid then populate_fluid_gui(root,unit.entity,player); fluid_views[player.index]=nil
	else populate_item_gui(root,unit.entity,player); item_views[player.index]=nil end
	-- Reattach without advancing the graph's clock just because layout changed.
	update(player,root)
	if not root.valid then return end -- reach or source ownership can change before a display event
	body=layout.body(root)
	auto=body.archive_mount and body.archive_mount.pds_archive
	if auto and text then
		local row=auto.automation.threshold
		row.pds_archive_threshold.text, row.units.selected_index, row.tags=text, scale, seen
		if row.visible then row.pds_archive_threshold.focus() end
	end
	if auto and offer and not unit.archive_job and intent.item == unit.item
		and intent.quality == auto.tags.selected and intent.archive_epoch == auto.tags.archive_epoch then
		local view=views[player.index]
		archive_gui.set_offer(auto,unit,offer); view.archive_dirty=true
		update(player,root)
		if root.valid and auto and auto.confirmation.visible then root.content.details.pds_dock.scroll_to_element(auto.confirmation) end
	end
end

local function quality_action(player, root, update, element)
	if root.tags.fluid then return end
	local unit = storage.units[root.tags.unit_number]
	if not (unit and item_unit.ensure_valid(unit, root.tags.unit_number)) then return end
	local access = player.force == unit.entity.force and can_access(player, unit.entity)
	quality_gui.action(root,unit,element,access)
	-- Selection and paging are not new stock observations or animation frames.
	update(player,root)
end

function M.on_gui_click(event)
	local element = event.element
	if not (element and element.valid and element.get_mod()==script.mod_name) then return end
	local player = game.get_player(event.player_index)
	local root, update, view = active_gui(player)
	if not (root and layout.current(root)) then return end
	if element.name:sub(1,6)=="pds_q_" then
		if element.type == "button" or element.type == "sprite-button" then quality_action(player,root,update,element) end
		return
	end
	if element==root.header.pds_close then
		if root.tags.fluid then close_fluid_gui(player) else close_item_gui(player) end
		untrack_closed(player)
		return
	elseif element==root.header.pds_inventory_toggle then
		local tags=root.tags;tags.inventory_open=not tags.inventory_open;root.tags=tags
		rebuild(player,root,update)
		return
	elseif element.name==quantum.toggle_name or element.name==quantum.cycle_name or element.name==quantum.pause_name then
		-- Reattachment alone takes no extra observation on a cold/load peer.
		view=view or view_for(root.tags.fluid and fluid_views or item_views,player,root)
		view.quantum=view.quantum or {}
		local changed
		if element.name==quantum.toggle_name then changed=quantum.toggle(player,root,view.quantum,element)
		elseif element.name==quantum.pause_name then changed=quantum.pause(player,root,element)
		else changed=quantum.cycle(player,root,element,event.button==defines.mouse_button_type.right) end
		if changed then update(player,root,true) end
		return
	end
	local handler=click_handlers[element.name]
	if handler and element.tags.unit_number == root.tags.unit_number then
		handler(player,element,event)
		refresh_after_click(player)
	end
end

function M.on_gui_selection_state_changed(event)
	local element=event.element
	if not (element and element.valid and element.get_mod()==script.mod_name) then return end
	local player=game.get_player(event.player_index)
	local root,update=active_gui(player)
	if not (root and layout.current(root)) then return end
	if element.name == "pds_q_policy" or element.name == "pds_q_select" then quality_action(player,root,update,element)
	elseif element.name==quantum.select_name and quantum.select(player,root,element) then update(player,root,true) end
end

function M.on_gui_confirmed(event)
	local element = event.element
	if not (element and element.valid and element.name == "pds_archive_threshold" and element.get_mod() == script.mod_name) then return end
	local player = game.get_player(event.player_index)
	apply_auto(player, element)
	refresh_after_click(player)
end

function M.on_gui_checked_state_changed(event)
	local element = event.element
	if not (element and element.valid and element.name == "pds_archive_auto" and element.get_mod() == script.mod_name) then return end
	local player = game.get_player(event.player_index)
	local unit, auto, view = auto_access(player, element)
	if not (unit and element == auto.pds_archive_auto) then
		local record = storage.units[element.tags.unit_number]
		element.state = record and record.archive_auto and record.archive_auto.enabled or false
		return
	end
	archive.set_auto_enabled(unit, element.state)
	view.archive_dirty = true
	refresh_after_click(player)
	if element.valid and element.state then auto.threshold.pds_archive_threshold.focus() end
end

function M.on_display_changed(event)
	if not storage.open_guis[event.player_index] then return end
	local player = game.get_player(event.player_index)
	local root, update = active_gui(player)
	if not root then return end
	if layout.needs_reflow(player,root) then rebuild(player,root,update)
	else layout.fit(player,root); quantum.resize(player,root); update(player,root) end
end

function M.on_gui_elem_changed(event)
	local element = event.element
	if not (element and element.valid and element.name == "fmu_fluid_select") then return end
	if element.get_mod() ~= script.mod_name then return end
	local player = game.get_player(event.player_index)
	local root = player.gui.screen[FLUID_GUI]
	if not (root and fluid_gui_opened(player, root) and layout.current(root)
		and root.tags.unit_number == element.tags.unit_number
		and layout.body(root).select_flow.fmu_fluid_select == element) then return end
	local fluid = element.elem_value
	local unit_data, unit_number = get_fluid_unit(player, element)
	if fluid and unit_data and not unit_data.item and unit_data.entity.get_fluid(1) == nil and prototypes.fluid[fluid]
		and fluid_unit.try_lock(unit_data, fluid) then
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
	local fluid = name == fluid_unit.name
	if not (fluid or variants.variants[name]) then return end
	local player = game.get_player(event.player_index)
	if not (fluid and storage.fluid_units or storage.units)[entity.unit_number] then
		-- An earlier mod may open the body inside its native build/clone event.
		-- Let the stock owner consume the event first; adopt a truly silent body
		-- only on the next GUI visit and only if it still has focus.
		mark_open(player, entity)
	elseif fluid then open_fluid_gui(player, entity)
	else open_item_gui(player, entity) end
end

function M.on_gui_closed(event)
	if not storage.open_guis[event.player_index] then return end
	local player = game.get_player(event.player_index)
	local gui_type = event.gui_type
	if gui_type == defines.gui_type.custom then
		local element = event.element
		if element and element.valid then
			if element==player.gui.screen[FLUID_GUI] then destroy_view(fluid_views,player,element)
			elseif element==player.gui.screen[ITEM_GUI] then destroy_view(item_views,player,element) end
		end
	else
		local gui = player.gui.relative[ITEM_GUI]
		if gui and gui_type == defines.gui_type.item then
			if not gui.tags.logistic and owned_stack(player, event.item) then destroy_view(item_views, player, gui) end
		elseif gui and gui_type == defines.gui_type.entity then
			local entity = event.entity
			if gui.tags.logistic and entity and entity.valid and entity.unit_number == gui.tags.unit_number then
				destroy_view(item_views, player, gui)
			end
		end
	end
	untrack_closed(player)
end

function M.on_player_changed_surface(event)
	if not storage.open_guis[event.player_index] then return end
	-- A deferred adoption belongs to the old surface/force too. Never close
	-- the player's new native window when cancelling that pending request.
	storage.open_guis[event.player_index] = true
	local player = game.get_player(event.player_index)
	if item_root(player) then close_item_gui(player) end
	close_fluid_gui(player)
	untrack_closed(player)
end

function M.on_player_removed(event)
	item_views[event.player_index], fluid_views[event.player_index] = nil, nil
	quantum.forget_player(event.player_index)
	storage.open_guis[event.player_index] = nil
	sync_refresh_handler()
end

return M
