-- Read-only view. Structural, pigment, instrument and sparse GUI caches are independent.
local shared = require "scripts.shared"
local renderer = require "scripts.quantum.renderer"
local model = require "scripts.quantum.model"
local field = require "scripts.quantum.field"
local modes = require "scripts.quantum.modes"
local layout = require "scripts.gui-layout"

local M = {toggle_name = "pds_quantum_toggle", cycle_name = "pds_quantum_cycle"}
local L = "pds-quantum."
local size = 384
local frame_step = 6
local empty = {}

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
	local body = parent.add{type="flow", name="quantum", direction="vertical"}
	body.style.vertical_spacing = 4
	body.add{type="line"}.style.width = size
	local canvas = body.add{type="button", name=M.cycle_name, mouse_button_filter={"left","right"}}
	canvas.style.size, canvas.style.padding = {size,240}, 0
	renderer.build(canvas)
	local label = layout.label(body,"scale")
	label.tooltip, label.style.font = {L.."scale-tip"}, "default-small"
	return body
end

-- Inside the storage pane. Hiding releases only this view's renderer and history.
function M.layout(player, root, view)
	local mount = layout.body(root).quantum_mount
	local body = mount.quantum
	local wanted = not preferences(player).hidden
	root.header[M.toggle_name].toggled = wanted
	root.header[M.toggle_name].tooltip = {L .. (wanted and "hide" or "show")}
	if wanted then
		if not body then body=build(mount) end
		if not view.screen then
			view.screen=renderer.attach(body[M.cycle_name].field)
			view.body=body
			view.track=existing_track(player.index,root)
		end
	else
		if body then body.destroy() end
		M.end_view(player.index, root.index)
		view.screen,view.draw,view.track,view.labels,view.body=nil,nil,nil,nil,nil
	end
	view.ready=true
end

function M.toggle(player, root, view, element)
	if element ~= root.header[M.toggle_name] then return false end
	write_preferences(player).hidden = not preferences(player).hidden
	M.layout(player,root,view)
	return true
end

function M.cycle(player, root, element, backwards)
	local body = layout.body(root).quantum_mount.quantum
	if not body or element ~= body[M.cycle_name] then return false end
	local index = modes.by_id[preferences(player).mode or modes.default] or 1
	index = (index - 1 + (backwards and -1 or 1)) % #modes.list + 1
	write_preferences(player).mode = modes.list[index].id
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

local function captions(view, body, sample, desc, mode)
	local key = view.labels or {}
	view.labels = key
	local mode_changed = key.mode ~= mode.id
	if mode_changed then
		body[M.cycle_name].tooltip = {L.."cycle-tip", {L..mode.id}, {L..mode.id.."-tip"}}
		key.mode = mode.id
	end
	if mode_changed or key.base ~= mode.base or key.tier ~= desc.tier or key.subunit ~= (sample.amount > 0) or key.scale_pending ~= sample.pending then
		local scale
		if sample.pending then scale = {L .. "scale-unavailable"}
		elseif desc.tier ~= nil then
			scale = (mode.base == "fib") and {L .. "scale-fib", desc.tier} or {L .. "scale-power", mode.base, desc.tier}
		else scale = {L .. (sample.amount == 0 and "scale-vacuum" or "scale-subunit")} end
		body.scale.caption = {"", {L..mode.id}, " · ", scale}
		key.base, key.tier, key.subunit, key.scale_pending = mode.base, desc.tier, sample.amount > 0, sample.pending
	end
	local explanation = not sample.pending and mode.scale_tooltip and desc or nil
	if not key.scale_ready or key.explanation ~= explanation then
		body.scale.tooltip = explanation and mode.scale_tooltip(explanation) or {L .. "scale-tip"}
		key.explanation, key.scale_ready = explanation, true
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
	local subgroup = proto and proto.subgroup
	local group = subgroup and subgroup.name
	local changed = track.identity ~= identity or track.pending ~= sample.pending or not track.signature
		or track.group ~= group or track.signature.fluid ~= (sample.fluid == true)
	if changed then
		track.signature = model.signature(proto and proto.name, group, sample.fluid)
		track.group, track.pending = group, sample.pending
	end

	sample.amount = model.finite_stock(sample.amount)
	local history_changed = false
	if sample.pending then
		track.identity, track.history, track.rate = nil, nil, nil
		track.settled, track.steady_since, track.still_history = nil, nil, nil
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
	local levels = old and old.teeth == teeth and old.power_levels or {}
	local power = levels[lit]
	if not power then power=field.power(teeth,lit);levels[lit]=power end
	local motion = dir == 0 and empty or field.motion(mode, desc, rate, track.phase, base, lanes, mark)
	renderer.update(view.screen,base,power,motion,mark)
	local draw = old or {}
	draw.geometry, draw.base, draw.desc, draw.mark = geometry, base, desc, mark
	draw.power_levels, draw.teeth, draw.lit = levels, teeth, lit
	draw.watts, draw.charge = sample.watts, sample.charge
	view.draw = draw
	captions(view, view.body, sample, desc, mode)
end

function M.invalidate(player, root, view)
	M.end_view(player.index, root.index)
	if view then view.track, view.draw, view.labels = nil, nil, nil end
end

return M
