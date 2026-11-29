-- Read-only view. Structural, pigment, instrument and sparse GUI caches are independent.
local shared = require "scripts.shared"
local renderer = require "scripts.quantum.renderer"
local model = require "scripts.quantum.model"
local field = require "scripts.quantum.field"
local modes = require "scripts.quantum.modes"

local M = {toggle_name = "pds_quantum_toggle", select_name = "pds_quantum_mode"}
local L = "pds-quantum."
local size = 384
local frame_step = 6
local choices = {}
local empty = {}
for i, mode in ipairs(modes.list) do choices[i] = {L .. mode.id} end

local function preferences(player)
	local all = storage.pds_quantum_preferences
	return all and all[player.index] or empty
end

local function write_preferences(player)
	local all = storage.pds_quantum_preferences or {}
	storage.pds_quantum_preferences = all
	all[player.index] = all[player.index] or {}
	return all[player.index]
end

-- Observations and their clock belong to an actual open window, not to the
-- disposable Lua cache used to draw it. No game state is changed in on_load.
local function existing_track(index, root)
	local tracks = storage.pds_quantum_tracks
	local track = tracks and tracks[index]
	if track and track.root == root.index then return track end
end

function M.end_view(index, root_id)
	local tracks = storage.pds_quantum_tracks
	local track = tracks and tracks[index]
	if track and (root_id == nil or root_id == track.root) then tracks[index] = nil end
end

local function start_track(index, root)
	local tracks = storage.pds_quantum_tracks or {}
	storage.pds_quantum_tracks = tracks
	local track = {root = root.index}
	tracks[index] = track
	return track
end

local function build(parent)
	local window = parent.add {type = "frame", name = "pds_quantum_window", direction = "vertical", caption = {L .. "title"}}
	window.style.width = 448
	local body = window.add {type = "flow", name = "quantum", direction = "vertical"}
	body.style.vertical_spacing = 3
	body.style.horizontal_align = "center"
	body.style.horizontally_stretchable = true
	local choice = body.add {type = "drop-down", name = M.select_name, items = choices, selected_index = 1}
	choice.style.width = size

	renderer.build(body)

	local stock_row = body.add {type = "flow", name = "stock_row", direction = "horizontal"}
	stock_row.style.vertical_align = "center"
	local icon = stock_row.add {type = "sprite", name = "material", resize_to_sprite = false}
	icon.style.size = 20
	icon.visible = false
	stock_row.add {type = "label", name = "stock", style = "semibold_label"}.style.width = size - 28
	for _, name in ipairs({"scale", "rate", "power"}) do
		local label = body.add {type = "label", name = name, tooltip = {L .. name .. "-tip"}}
		label.style.font = "default-small"
		label.style.width = size
	end
	return window
end

-- One vertical stack. Short displays scroll the stack, never replace storage actions.
function M.layout(player, root, view)
	local dock = root.pds_dock
	local form, window = dock.form, dock.pds_quantum_window
	local wanted = not preferences(player).hidden
	local changed = (window ~= nil) ~= wanted
	dock.style.maximal_height = math.max(160, math.floor(player.display_resolution.height / player.display_scale) - 72)
	form.visible = true
	form[M.toggle_name].caption = {L .. (wanted and "hide" or "show")}
	if wanted then
		if window and window.quantum.field.tags.renderer ~= 2 then
			changed = true
			window.destroy();window=nil
			M.end_view(player.index, root.index)
			view.screen,view.draw,view.labels=nil,nil,nil
		end
		if not window then window=build(dock) end
		if not view.screen then
			local body=window.quantum
			if #body[M.select_name].items ~= #choices then body[M.select_name].items=choices end
			view.screen=renderer.attach(body.field)
			view.body=body
			view.track=existing_track(player.index,root)
		end
	else
		if window then window.destroy() end
		M.end_view(player.index, root.index)
		view.screen,view.draw,view.track,view.labels,view.body=nil,nil,nil,nil,nil
	end
	view.ready=true
	if changed and root.tags.fluid then root.force_auto_center() end
end

function M.toggle(player, root, view, element)
	if element ~= root.pds_dock.form[M.toggle_name] then return false end
	write_preferences(player).hidden = root.pds_dock.pds_quantum_window ~= nil
	M.layout(player,root,view)
	return true
end

function M.select(player, root, element)
	local w = root.pds_dock.pds_quantum_window
	if not w or element ~= w.quantum[M.select_name] then return false end
	local mode = modes.list[element.selected_index]
	if mode then write_preferences(player).mode = mode.id end
	return true
end

function M.forget_player(index)
	local all = storage.pds_quantum_preferences
	if all then all[index] = nil end
	M.end_view(index)
end

function M.due(view, tick, force)
	local last = view.track and view.track.tick
	return view.screen and (force or not last or tick - last >= frame_step)
end

local function integer(n)
	if n >= 1e15 then return string.format("%.5g", n) end
	return shared.format_exact(n)
end

local function captions(view, body, sample, observation, desc, mode, position)
	local key = view.labels or {}
	view.labels = key
	local picker = body[M.select_name]
	if picker.selected_index ~= position then picker.selected_index = position end
	if key.mode ~= mode.id then
		picker.tooltip = {L .. mode.id .. "-tip"}
		key.mode = mode.id
	end

	local proto = sample.prototype
	local icon = body.stock_row.material
	if not key.material_ready or key.material ~= observation.identity then
		icon.visible = proto ~= nil
		if proto then
			icon.sprite = (sample.fluid and "fluid/" or "item/") .. proto.name
			local quality = sample.quality and prototypes.quality[sample.quality]
			icon.tooltip = quality and {"", proto.localised_name, " · ", quality.localised_name} or proto.localised_name
		end
		key.material = observation.identity
		key.material_ready = true
	end
	if key.amount ~= sample.amount or key.pending ~= sample.pending then
		local label = body.stock_row.stock
		if sample.pending then
			label.caption = {L .. "pending"}
			label.tooltip = {L .. "pending-tip"}
		else
			local num = sample.fluid and shared.format_fractional(sample.amount) or integer(sample.amount)
			label.caption = {L .. (sample.fluid and "stock-fluid" or "stock-items"), num}
			label.tooltip = sample.fluid and num or shared.format_exact(sample.amount)
		end
		key.amount, key.pending = sample.amount, sample.pending
	end
	if key.base ~= mode.base or key.tier ~= desc.tier or key.subunit ~= (sample.amount > 0) or key.scale_pending ~= sample.pending then
		local scale = body.scale
		if sample.pending then scale.caption = {L .. "scale-unavailable"}
		elseif desc.tier ~= nil then
			scale.caption = (mode.base == "fib") and {L .. "scale-fib", desc.tier} or {L .. "scale-power", mode.base, desc.tier}
		else scale.caption = {L .. (sample.amount == 0 and "scale-vacuum" or "scale-subunit")} end
		key.base, key.tier, key.subunit, key.scale_pending = mode.base, desc.tier, sample.amount > 0, sample.pending
	end
	local explanation = not sample.pending and mode.scale_tooltip and desc or nil
	if not key.scale_ready or key.explanation ~= explanation then
		body.scale.tooltip = explanation and mode.scale_tooltip(explanation) or {L .. "scale-tip"}
		key.explanation, key.scale_ready = explanation, true
	end
	local rate = observation.rate
	if key.rate ~= rate or key.rate_pending ~= sample.pending then
		if rate == nil then
			body.rate.caption = {L .. (sample.pending and "rate-unavailable" or "rate-measuring")}
		else
			local amount = (rate > 0 and "+" or rate < 0 and "−" or "") .. shared.format_fractional(math.abs(rate))
			body.rate.caption = {L .. (sample.fluid and "rate-fluid" or "rate-items"), amount}
		end
		key.rate, key.rate_pending = rate, sample.pending
	end
	local demand = key.demand
	if key.watts ~= sample.watts then
		key.watts = sample.watts
		demand = string.format("%.3g", sample.watts / 1e6)
	end
	local charge = math.floor(sample.charge * 100 + 0.5)
	if key.demand ~= demand or key.charge ~= charge then
		body.power.caption = {L .. "power", demand, charge}
		key.demand, key.charge = demand, charge
	end
end

function M.render(player, root, view, sample, tick, pass)
	local old = view.draw
	local track = view.track or existing_track(player.index,root) or start_track(player.index,root)
	view.track = track
	local elapsed = track.tick and math.max(0, tick - track.tick) or 0
	track.tick = tick
	local proto = sample.prototype
	local identity = proto and (proto.name .. ":" .. (sample.quality or "")) or nil
	local changed = track.identity ~= identity or track.pending ~= sample.pending or not track.signature
	if changed then
		local group = proto and proto.subgroup
		track.signature = model.signature(proto and proto.name, group and group.name, sample.fluid)
		track.pending = sample.pending
	end

	sample.amount = model.finite_stock(sample.amount)
	local history_changed = false
	if sample.pending then
		track.identity, track.history, track.rate = nil, nil, nil
	else
		history_changed = model.observe(track, tick, identity, sample.amount, sample.fluid and shared.epsilon or 0)
	end
	local rate = track.rate
	local dir = rate ~= nil and (rate > 0 and 1 or rate < 0 and -1 or 0) or 0
	if changed or track.dir ~= dir then track.phase = 0 end
	track.dir = dir
	local lanes
	if dir ~= 0 then
		local speed
		speed, lanes = model.transport(rate)
		track.phase = ((track.phase or 0) + speed * elapsed / 60) % 1
	end

	local i = modes.by_id[preferences(player).mode or modes.default] or 1
	local mode = modes.list[i]
	local history_dirty=mode.history and history_changed
	local settled=track.settled
	if history_dirty then
		local history=track.history or empty
		settled=#history>1 and tick-history[1].tick>=model.history_window and history[1].tick>=track.steady_since
		if settled and track.settled then history_dirty=false end
	end
	local content_changed = track.mode ~= mode.id or track.amount ~= sample.amount or changed or history_dirty
	if content_changed then
		track.mode,track.amount,track.draw_tick = mode.id,sample.amount,tick
		track.still_history = nil
		-- The stable Timeline keeps its last drawn positions even as equal-valued
		-- observations slide through the live window. Keep those exact samples.
		if mode.history and settled and track.history then
			local still = {}
			for i, value in ipairs(track.history) do still[i] = value end
			track.still_history = still
		end
	end
	track.settled=settled
	local desc, base, geometry, mark
	if content_changed or not old then
		desc = field.describe(mode,sample.amount,track.signature,track.draw_tick,track.still_history or track.history or empty)
		base,geometry,mark = field.layers(mode,desc,old and old.geometry,pass)
	else desc,base,geometry,mark = old.desc,old.base,old.geometry,old.mark end
	local teeth, lit
	if old and old.watts == sample.watts and old.charge == sample.charge then
		teeth, lit = old.teeth, old.lit
	else
		teeth, lit = model.power_marks(sample.watts, sample.charge)
	end
	local power_changed = not old or old.teeth ~= teeth or old.lit ~= lit
	local power = power_changed and field.power(teeth, lit) or old.power
	local motion = dir == 0 and empty or field.motion(mode, desc, rate, track.phase, base, lanes, mark)
	renderer.update(view.screen,base,power,motion,mark)
	local draw = old or {}
	draw.geometry,draw.settled = geometry,settled
	draw.mode, draw.amount, draw.base, draw.desc, draw.mark = mode.id, sample.amount, base, desc, mark
	draw.power, draw.motion, draw.teeth, draw.lit = power, motion, teeth, lit
	draw.watts, draw.charge = sample.watts, sample.charge
	view.draw = draw
	captions(view, view.body or root.pds_dock.pds_quantum_window.quantum, sample, track, desc, mode, i)
end

function M.invalidate(player, root, view)
	M.end_view(player.index, root.index)
	if view then view.track = nil end
end

return M
