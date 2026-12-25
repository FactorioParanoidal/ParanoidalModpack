-- Unit observations, not player/view state. Six equal ten-second deltas, one
-- publication per simulated minute. Forced actions can witness a high but do
-- not advance or shift the minute; no inventory reads are made here.
local M = {}
local step, length, tick_step = 600, 3600, 60
local max, min, abs, floor = math.max, math.min, math.abs, math.floor
M.eta_step = 180
M.fluid_epsilon = 0.001

function M.clear(unit)
	unit.telemetry = nil
end

function M.rebase(unit)
	local s = unit.telemetry
	if not s then return end
	s.start, s.last, s.balance, s.finished, s.stable = nil, nil, nil, nil, nil
	s.temperature_change = nil
end

local function start(s, tick, amount, temperature)
	s.start, s.last, s.first_amount, s.first_temp = tick, tick, amount, temperature
	s.next_sample, s.sample_amount = tick + step, amount
	s.low, s.high, s.temp_complete = nil, nil, temperature ~= nil
end

function M.observe(unit, tick, amount, temperature, periodic)
	if not unit.item then return end
	local s = unit.telemetry
	if not s then s = {peak=0, pending_peak=0}; unit.telemetry = s end
	s.pending_peak = max(s.pending_peak, amount)
	if temperature ~= nil then
		s.min_temp = min(s.min_temp or temperature, temperature)
		s.max_temp = max(s.max_temp or temperature, temperature)
	end
	if not periodic then return end
	if not s.start or tick ~= s.last + tick_step then
		M.rebase(unit)
		start(s, tick, amount, temperature)
		return
	end
	s.last = tick
	if temperature == nil then s.temp_complete = false end
	if tick ~= s.next_sample then return end
	local delta = amount - s.sample_amount
	s.low, s.high = min(s.low or delta, delta), max(s.high or delta, delta)
	s.sample_amount, s.next_sample = amount, tick + step
	if tick - s.start ~= length then return end

	local epsilon = unit.quality and 0 or M.fluid_epsilon
	local balance = amount - s.first_amount
	if abs(balance) <= epsilon then balance = 0 end
	local average = balance / 6
	-- Refuse a one-off withdrawal, reversals or a sharp change in cadence.
	-- One unit of slack allows steady discrete low-volume item transfers.
	local slack = unit.quality and 1 or M.fluid_epsilon
	s.stable = balance < 0 and s.high <= epsilon and
		s.high - s.low <= max(0.65 * -average, slack) and s.low >= 2 * average - epsilon
	s.balance, s.finished, s.finished_amount = balance, tick, amount
	if s.temp_complete and temperature ~= nil then
		s.temperature_change = temperature - s.first_temp
	else s.temperature_change = nil end
	s.peak, s.pending_peak = max(s.peak, s.pending_peak), amount
	start(s, tick, amount, temperature)
end

function M.estimate(s, tick, amount, epsilon)
	if not (s and s.finished and tick - s.finished < length + tick_step) then return 'measuring' end
	if s.balance >= 0 or amount <= epsilon then return nil end
	if not s.stable then return 'unstable' end
	local elapsed = tick - s.finished
	local expected = -s.balance * elapsed / length
	local actual = s.finished_amount - amount
	if actual < -max(epsilon, -s.balance * 0.05) or actual - expected > max(epsilon, -s.balance / 3) or
		(elapsed >= step and abs(actual - expected) > max(epsilon, expected * 0.75, -s.balance / 12)) then
		return 'unstable'
	end
	local remaining = amount * 60 / -s.balance
	if remaining >= 60 * 60 * 24 * 100 then return 'long' end
	return 'time', max(5, floor(remaining / 5 + 0.5) * 5)
end

return M
