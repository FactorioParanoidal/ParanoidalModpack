local flib_gui = require("__flib__.gui")
local collector = require("scripts.gui.collector")
local filters = require("scripts.gui.utils.filters")
local util = require("scripts.gui.util")

local M = { name = "cybersyn-network-status", update_interval = 10 }
local NAME = M.name
local MODES = { { NAME .. ".supply" }, { NAME .. ".request" }, { NAME .. ".delivery" } }
local SUPPLY, REQUEST, DELIVERY = 1, 2, 3
local MIN, MAX = -2147483648, 2147483647
local MIN_REFRESH_TICKS, MAX_STATIONS_PER_STEP = 60, 128
local PREVIEW_SIZE = 24
local EMPTY = {}

local function localise(key)
	return { NAME .. "." .. key }
end

local function normalise(config)
	if type(config) ~= "table" then config = EMPTY end
	local network = config.network
	local mask = config.mask
	return {
		mode = MODES[config.mode] and config.mode or SUPPLY,
		network = type(network) == "string" and util.prototype_from_name(network) and network or nil,
		mask = type(mask) == "number" and mask >= MIN and mask <= MAX and mask == math.floor(mask) and mask or -1,
		enabled = config.enabled ~= false,
	}
end

local function state()
	if not storage.network_status then storage.network_status = { entries = {}, views = {} } end
	return storage.network_status
end

local function entry_for(entity)
	local s = storage.network_status
	return s and s.entries[entity.unit_number]
end

-- Sections are owned by this script. Blueprints and vanilla settings paste can bring copied sections with them.
local function reset_output(entry)
	local control = entry.entity.get_or_create_control_behavior()
	for i = control.sections_count, 2, -1 do control.remove_section(i) end
	local section = control.get_section(1) or control.add_section()
	section.group = ""
	section.active = true
	section.multiplier = 1
	section.filters = {}
	control.enabled = entry.config.enabled
	entry.counts, entry.signals = nil, nil
	entry.force = entry.entity.force.index
end

local function configure(entity, config)
	local s = state()
	local id = entity.unit_number
	local entry = s.entries[id] or { entity = entity }
	entry.config = normalise(config)
	s.entries[id] = entry
	reset_output(entry)
	s.next_pass = nil
	return entry
end

function M.on_built(entity, tags, source)
	local from = source and source.valid and source.name == NAME and entry_for(source)
	configure(entity, from and from.config or (tags and tags[NAME]))
end

function M.on_paste(event)
	local entity = event.destination
	local from = event.source
	local src = from and from.valid and from.name == NAME and entry_for(from)
	local entry = entry_for(entity)
	configure(entity, src and src.config or (entry and entry.config))
end

function M.on_blueprint(event)
	local s = storage.network_status
	if not s or not next(s.entries) then return end
	local blueprint = event.stack
	if not (blueprint and blueprint.valid_for_read and blueprint.is_blueprint) then
		blueprint = event.record
		if not (blueprint and blueprint.valid and blueprint.type == "blueprint") then return end
	end
	local count = blueprint.get_blueprint_entity_count()
	for index, entity in pairs(event.mapping.get()) do
		if index <= count and entity.valid and entity.name == NAME then
			local entry = entry_for(entity)
			if entry then blueprint.set_blueprint_entity_tag(index, NAME, entry.config) end
		end
	end
end

function M.on_configuration_changed()
	local s = storage.network_status
	if not s then return end
	s.pass, s.next_pass = nil, nil
	for id, entry in pairs(s.entries) do
		if entry.entity.valid then
			entry.config = normalise(entry.config)
			reset_output(entry)
		else
			s.entries[id] = nil
		end
	end
end

local function sum(counts, hash, count)
	counts[hash] = (counts[hash] or 0) + count
end

local function add_stock_or_requests(station, stop, supply, request)
	for _, v in pairs(stop.tick_signals) do
		local kind = collector.advertised_kind(station, v.signal, v.count, v.signal.type or "item")
		if supply and kind == "provided" then
			sum(supply.counts, hash_signal(v.signal), v.count)
		elseif request and kind == "requested" and stop.requested then
			local hash = hash_signal(v.signal)
			if stop.requested[hash] then sum(request.counts, hash, v.count) end
		end
	end
end

local function collect_station(station, group)
	local network = station.network_name
	-- Secondary stops have their own masks, but use the station's network name too.
	if group.network and network ~= NETWORK_EACH and group.network ~= network then return end
	local primary = network and not station.is_warming_up and station.primary_stop
	local matched = filters.network_passes(network, station.network_mask, group)
	local reports = group.reports
	local supply, request, delivery = reports[SUPPLY], reports[REQUEST], reports[DELIVERY]
	local needs_rows = supply or request
	if matched and primary and needs_rows then add_stock_or_requests(station, primary, supply, request) end
	if primary and station.inv_stops and (needs_rows or not matched) then
		for unit, entity in pairs(station.secondary_inv_combs) do
			local inv = entity.valid and station.inv_stops[unit]
			if inv and filters.network_passes(network, inv.network_mask, group) then
				matched = true
				if not needs_rows then break end
				add_stock_or_requests(station, inv, supply, request)
			end
		end
	end
	-- Like the manager's In transit column, count the receiver's commitments once if any row matches.
	if delivery and matched then
		for hash, count in pairs(station.deliveries) do
			if count > 0 then sum(delivery.counts, hash, count) end
		end
	end
end

local function start_pass(entries)
	local groups = {}
	for _, entry in pairs(entries) do
		local config = entry.config
		if config.enabled then
			local by_config = get_or_create(groups, entry.force)
			local key = config.mask .. ":" .. (config.network or "")
			local group = by_config[key]
			if not group then
				group = { mask = config.mask, network = config.network, reports = {} }
				by_config[key] = group
			end
			local report = group.reports[config.mode]
			if not report then
				report = { counts = {}, clients = {} }
				group.reports[config.mode] = report
			end
			report.clients[#report.clients + 1] = { entry = entry, config = config }
		end
	end
	if not next(groups) then return end
	local ids = {}
	for id in pairs(storage.stations) do ids[#ids + 1] = id end
	return { by_filter = groups, ids = ids, i = 0 }
end

local function make_signals(counts)
	local hashes = {}
	for hash in pairs(counts) do hashes[#hashes + 1] = hash end
	table.sort(hashes)
	local signals = {}
	for _, hash in ipairs(hashes) do
		local name, quality = unhash_signal(hash)
		local kind = prototypes.item[name] and "item" or prototypes.fluid[name] and "fluid"
		if kind and (not quality or prototypes.quality[quality]) then
			local count = counts[hash]
			signals[#signals + 1] = {
				value = { type = kind, name = name, quality = quality or "normal" },
				min = math.max(MIN, math.min(MAX, count)),
			}
		end
	end
	return signals
end

local function same_counts(a, b)
	for hash, count in pairs(a) do if b[hash] ~= count then return false end end
	for hash in pairs(b) do if not a[hash] then return false end end
	return true
end

local function publish(report, force)
	local signals, unchanged
	for _, client in ipairs(report.clients) do
		local entry = client.entry
		if entry.entity.valid and entry.config == client.config and entry.force == force then
			-- Clients published together share their previous counts table. A section
			-- write can raise synchronous events, so never reuse a comparison across it.
			local counts = entry.counts
			if counts and (counts == unchanged or same_counts(counts, report.counts)) then
				unchanged = counts
			else
				unchanged = nil
				signals = signals or make_signals(report.counts)
				entry.entity.get_control_behavior().get_section(1).filters = signals
				entry.counts, entry.signals = report.counts, signals
			end
		end
	end
end

local function finish_pass(s, pass)
	for force, groups in pairs(pass.by_filter) do
		for _, group in pairs(groups) do
			for _, report in pairs(group.reports) do publish(report, force) end
		end
	end
	s.pass = nil
end

local function render(view, entry)
	local signals = entry.signals
	local key = signals or entry.config.enabled
	if key == view.rendered then return end
	view.rendered = key
	local n = signals and #signals or 0
	local visible = math.min(n, PREVIEW_SIZE)
	local slots = view.slots
	for i = #slots.children, visible + 1, -1 do slots[tostring(i)].destroy() end
	for i = 1, visible do
		local value = signals[i].value
		local slot = slots[tostring(i)] or slots.add { type = "sprite-button", name = tostring(i), style = "slot_button" }
		slot.sprite = value.type .. "/" .. value.name
		slot.number = signals[i].min
		slot.elem_tooltip = value.type == "item" and { type = "item-with-quality", name = value.name, quality = value.quality }
			or { type = "fluid", name = value.name }
		slot.quality = value.type == "item" and value.quality ~= "normal" and value.quality or nil
	end
	if not entry.config.enabled then view.status.caption = localise("disabled")
	elseif not signals then view.status.caption = localise("waiting")
	elseif n == 0 then view.status.caption = localise("empty")
	elseif n > visible then view.status.caption = { NAME .. ".preview", visible, n }
	else view.status.caption = localise("signals") end
end

local function close_view(player_index, view)
	storage.network_status.views[player_index] = nil
	if view.frame.valid then view.frame.destroy() end
end

function M.tick()
	local s = storage.network_status
	if not s then return end
	for id, entry in pairs(s.entries) do
		if not entry.entity.valid then
			s.entries[id] = nil
		elseif entry.force ~= entry.entity.force.index then
			reset_output(entry)
			s.next_pass = nil
		end
	end
	-- A save can resume inside a pass produced by the older per-mode collector. Restart just that scratch pass.
	if s.pass and not s.pass.by_filter then s.pass, s.next_pass = nil, nil end
	if not s.pass and (not s.next_pass or game.tick >= s.next_pass) then
		s.pass = start_pass(s.entries)
		s.next_pass = game.tick + MIN_REFRESH_TICKS
	end
	local pass = s.pass
	if pass then
		local ids = pass.ids
		local budget = math.min(MAX_STATIONS_PER_STEP, math.max(16, math.ceil(#ids / 6)))
		local last = math.min(#ids, pass.i + budget)
		for i = pass.i + 1, last do
			local st = storage.stations[ids[i]]
			local stop = st and st.entity_stop
			if stop and stop.valid then
				local groups = pass.by_filter[stop.force.index]
				if groups and st.entity_comb1 and st.entity_comb1.valid then
					for _, group in pairs(groups) do collect_station(st, group) end
				end
			end
		end
		pass.i = last
		if last == #ids then finish_pass(s, pass) end
	end
	for player_index, view in pairs(s.views) do
		local player = game.get_player(player_index)
		if not (view.frame.valid and view.entity.valid and player and player.force == view.entity.force and player.opened == view.frame) then
			close_view(player_index, view)
		else
			render(view, entry_for(view.entity))
		end
	end
end

local function get_view(event)
	local s = storage.network_status
	local view = s and s.views[event.player_index]
	if view and view.frame.valid and event.element and event.element.valid then
		local element = event.element
		while element do
			if element == view.frame then return view end
			element = element.parent
		end
	end
end

local function close(event)
	local view = get_view(event)
	if view then close_view(event.player_index, view) end
end

local function apply(event)
	local view = get_view(event)
	if not (view and view.entity.valid and game.get_player(event.player_index).force == view.entity.force) then return end
	local text = view.mask.text
	local mask = tonumber(text)
	if text ~= "" and (not mask or mask < MIN or mask > MAX or mask ~= math.floor(mask)) then
		view.error.visible = true
		return
	end
	view.error.visible = false
	local network = view.network.elem_value
	local entry = configure(view.entity, { mode = view.mode.selected_index, network = network and network.name,
		mask = mask, enabled = view.output_enabled.state })
	render(view, entry)
end

local function open(_, player, entity, is_ghost)
	if is_ghost or player.force ~= entity.force then
		player.opened = nil
		return
	end
	local s = state()
	local previous = s.views[player.index]
	if previous then close_view(player.index, previous) end
	local entry = entry_for(entity) or configure(entity)
	local config = entry.config
	local events = defines.events
	local refs, frame = flib_gui.add(player.gui.screen, { {
		type = "frame", name = NAME, direction = "vertical", handler = { [events.on_gui_closed] = close },
		children = {
			{ type = "flow", name = "title", children = {
				{ type = "label", style = "frame_title", caption = { "entity-name." .. NAME },
					elem_mods = { ignored_by_interaction = true } },
				{ type = "empty-widget", style = "flib_titlebar_drag_handle", elem_mods = { ignored_by_interaction = true } },
				{ type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
					handler = { [events.on_gui_click] = close } },
			} },
			{ type = "frame", direction = "vertical", style = "inside_shallow_frame_with_padding", children = {
				{ type = "entity-preview", style = "wide_entity_button", name = "entity_preview",
					style_mods = { height = 96 } },
				{ type = "table", column_count = 2, style_mods = { horizontal_spacing = 12, vertical_spacing = 6 }, children = {
					{ type = "label", caption = localise("mode") },
					{ type = "drop-down", name = "mode", items = MODES, selected_index = config.mode },
					{ type = "label", caption = localise("network") },
					{ type = "choose-elem-button", name = "network", elem_type = "signal", tooltip = localise("network-tip"),
						elem_mods = { elem_value = config.network and util.signalid_from_name(config.network) or nil } },
					{ type = "label", caption = localise("id") },
					{ type = "textfield", name = "mask", text = config.mask == -1 and "" or tostring(config.mask),
						numeric = true, allow_negative = true, tooltip = localise("id-tip"),
						handler = { [events.on_gui_confirmed] = apply }, style_mods = { width = 122 } },
				} },
				{ type = "label", name = "error", caption = localise("invalid-id"), visible = false },
				{ type = "flow", style_mods = { vertical_align = "center" }, children = {
					{ type = "checkbox", name = "output_enabled", caption = localise("enabled"), state = config.enabled },
					{ type = "empty-widget", style = "flib_horizontal_pusher" },
					{ type = "button", name = "apply", caption = localise("apply"), handler = { [events.on_gui_click] = apply } },
				} },
				{ type = "line" },
				{ type = "label", name = "status" },
				{ type = "table", name = "slots", column_count = 8, style = "slot_table" },
			} },
		},
	} })
	refs.title.drag_target = frame
	refs.entity_preview.entity = entity
	frame.auto_center = true
	player.opened = frame
	refs.frame, refs.entity = frame, entity
	s.views[player.index] = refs
	render(refs, entry)
end

function M.register_gui()
	flib_gui.add_handlers({ close = close, apply = apply }, nil, NAME)
	add_entity_opened_handler(NAME, open)
end

return M
