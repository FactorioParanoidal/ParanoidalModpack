local shared = require "scripts.shared"
local telemetry = require "scripts.telemetry"
local M = {}
local L = "pds-observation."
local revision = 3
local rate_locale = "pds-quantum."

local function label(parent, name, tip)
	local x = parent.add {type="label", name=name, tooltip={L..tip}}
	x.style.font = "default-small"
	x.style.width, x.style.single_line = 384, false
	return x
end

local function build(body)
	local box = body.add {type="flow", name="pds_observation", direction="vertical", tags={revision=revision}}
	box.style.vertical_spacing = 2
	label(box,"peak","peak-tip")
	label(box,"balance","balance-tip")
	local rate = label(box,"rate","balance-tip")
	rate.tooltip, rate.visible = {rate_locale.."rate-tip"}, false
	label(box,"eta","eta-tip")
	label(box,"thermal","temperature-tip")
	return box
end

local function quantity(n, fluid, low)
	if not fluid then return shared.format_item_total(n, low) end
	if low and math.abs(low) >= telemetry.fluid_epsilon then return shared.format_volume(n, low) end
	return shared.format_fractional(n)
end

local function format_eta(state, tick, sample)
	local status, secs = telemetry.estimate(state, tick, sample.total, sample.is_fluid and telemetry.fluid_epsilon or 0, sample.low)
	if status == "time" then return {L.."eta", math.floor(secs / 60), string.format("%02d", secs % 60)} end
	if status then return {L..status} end
end

local function show(view, box, name, caption, present)
	present(view, name.."-visible", box, name, "visible", caption ~= nil)
	if caption then present(view, name, box, name, "caption", caption) end
end

local function update_temperature(view, box, unit, temp, state, present)
	local deep = unit.count > telemetry.fluid_epsilon and unit.temperature or nil
	local delta, low, high = state and state.temperature_change, state and state.min_temp, state and state.max_temp
	if view.thermal_ready and view.temp == temp and view.deep == deep and view.delta == delta and view.low == low and view.high == high then return end
	view.thermal_ready, view.temp, view.deep, view.delta, view.low, view.high = true, temp, deep, delta, low, high
	local caption
	if temp ~= nil then
		local now = string.format("%.1f", temp)
		if delta ~= nil then caption = {L.."temperature-minute", now, string.format("%+.1f", delta), string.format("%.1f", low), string.format("%.1f", high)}
		elseif low then caption = {L.."temperature-range", now, string.format("%.1f", low), string.format("%.1f", high)}
		else caption = {L.."temperature", now} end
		local tip = deep and math.abs(deep-temp) > 0.01 and
			{"", {L.."temperature-tip"}, "\n", {L.."temperature-depth", string.format("%.1f",deep)}} or {L.."temperature-tip"}
		present(view,"thermal-tip",box,"thermal","tooltip",tip)
	end
	show(view,box,"thermal",caption,present)
end

function M.update(q, unit, sample, tick, present)
	local body = q and q.body
	if not body then return end
	local box = body.pds_observation
	if box and box.tags.revision ~= revision then box.destroy(); box = nil end
	box = box or build(body)
	if q.observation_box ~= box then
		q.observation_box, q.observation_labels, q.eta_tick = box, {}, nil
	end
	local view = q.observation_labels
	local s, fluid, busy = unit.telemetry, sample.is_fluid, unit.archive_job ~= nil
	local observation = s and s.finished
	local locked = sample.proto ~= nil
	if view.locked~=locked then box.visible,view.locked=locked,locked; q.eta_tick=nil end
	if not locked then return end
	-- Current physical temperature is a reading, not a three-second ETA.
	if fluid then update_temperature(view,box,unit,sample.temperature,s,present) end
	local blocked = unit.filter_blocked
	local seconds = not busy and not blocked and telemetry.until_balance(s,tick) or nil
	local trial = s and s.peak == 0 and s.pending_peak or nil
	local low = trial and s.pending_low or nil
	if view.seconds == seconds and view.trial == trial and view.trial_low == low and view.blocked == blocked
		and view.finished == observation and view.state == s and view.fluid == fluid and view.busy == busy
		and q.eta_tick and tick-q.eta_tick < telemetry.eta_step then return end
	view.seconds, view.trial, view.trial_low, view.blocked = seconds, trial, low, blocked
	q.eta_tick = tick
	view.finished, view.state, view.fluid, view.busy = observation, s, fluid, busy
	local function display(name, caption) show(view,box,name,caption,present) end
	if not fluid then display("thermal",nil) end
	if s and s.peak > 0 then display("peak", {L..(fluid and "peak-fluid" or "peak-items"), quantity(s.peak, fluid, s.peak_low)})
	elseif trial and trial > 0 then display("peak", {L..(fluid and "peak-trial-fluid" or "peak-trial-items"), quantity(trial, fluid, low)})
	else display("peak",{L.."peak-pending"}) end
	local balance = s and s.balance
	if busy then display("balance", {L.."paused"})
	elseif blocked then display("balance", {L.."blocked"})
	elseif seconds then display("balance", {L.."measuring-left", seconds})
	elseif balance == nil then display("balance", {L.."measuring"})
	elseif balance == 0 then display("balance", {L.."flat"})
	else
		local key = balance > 0 and "gain-" or "loss-"
		local remainder = s.balance_low
		if remainder and balance < 0 then remainder = -remainder end
		display("balance", {L..key..(fluid and "fluid" or "items"), quantity(math.abs(balance), fluid, remainder)})
	end
	display("eta", not busy and not blocked and balance and balance < 0 and format_eta(s, tick, sample) or nil)
end

-- Keep the slice's existing measurement and lifetime; only its label moved.
function M.update_rate(q, track, fluid, present)
	local box, view = q.observation_box, q.observation_labels
	if not box then return end
	local visible = track ~= nil
	local rate, pending = track and track.rate, track and track.pending
	if view.rate_visible ~= visible then
		box.rate.visible, view.rate_visible = visible, visible
	end
	if not visible or (view.rate == rate and view.rate_pending == pending and view.rate_fluid == fluid) then return end
	local caption
	if rate == nil then caption = {rate_locale..(pending and "rate-unavailable" or "rate-measuring")}
	else
		local amount = (rate > 0 and "+" or rate < 0 and "−" or "") .. shared.format_fractional(math.abs(rate))
		caption = {rate_locale..(fluid and "rate-fluid" or "rate-items"), amount}
	end
	present(view,"rate_caption",box,"rate","caption",caption)
	view.rate, view.rate_pending, view.rate_fluid = rate, pending, fluid
end

return M
