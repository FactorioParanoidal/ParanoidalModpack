-- Unit observations, not player/view state. Six equal ten-second deltas, one
-- publication per simulated minute. Forced actions can witness a high but do
-- not advance or shift the minute; no inventory reads are made here.
local reading = require "scripts.amount"
local M = {}
local step, length, tick_step = 600, 3600, 60
local max, min, abs, floor = math.max, math.min, math.abs, math.floor
M.eta_step = 180

-- The first published balance needs a full interval after any observation gap.
function M.until_balance(s,tick)
	if not (s and s.start and not s.finished and tick>=s.start and tick<s.start+length) then return end
	return math.ceil((s.start+length-tick)/tick_step)
end
M.fluid_epsilon = 0.001

function M.clear(unit)
	unit.telemetry = nil
end

function M.rebase(unit)
	local s = unit.telemetry
	if not s then return end
	s.start, s.last, s.balance, s.finished, s.stable = nil, nil, nil, nil, nil
	s.first_low, s.sample_low, s.finished_low, s.balance_low = nil, nil, nil, nil
	s.temperature_change = nil
end

local function start(s, tick, amount, temperature, low)
	s.start, s.last, s.first_amount, s.first_temp = tick, tick, amount, temperature
	s.first_low, s.sample_low = low, low
	s.next_sample, s.sample_amount = tick + step, amount
	s.low, s.high, s.temp_complete = nil, nil, temperature ~= nil
end

function M.observe(unit, tick, amount, temperature, periodic, low)
	if not unit.item then return end
	local s = unit.telemetry
	if not s then s = {peak=0, pending_peak=0}; unit.telemetry = s end
	if reading.above(amount, low, s.pending_peak, s.pending_low) then
		s.pending_peak, s.pending_low = amount, low
	end
	if temperature ~= nil then
		if not s.min_temp or temperature < s.min_temp then s.min_temp = temperature end
		if not s.max_temp or temperature > s.max_temp then s.max_temp = temperature end
	end
	if not periodic then return end
	if not s.start or tick ~= s.last + tick_step then
		M.rebase(unit)
		start(s, tick, amount, temperature, low)
		return
	end
	s.last = tick
	if s.temp_complete and temperature == nil then s.temp_complete = false end
	if tick ~= s.next_sample then return end
	local delta = reading.delta(amount, low, s.sample_amount, s.sample_low)
	s.low, s.high = min(s.low or delta, delta), max(s.high or delta, delta)
	s.sample_amount, s.sample_low, s.next_sample = amount, low, tick + step
	if tick - s.start ~= length then return end

	local epsilon = unit.quality and 0 or M.fluid_epsilon
	local balance, residual = reading.delta(amount, low, s.first_amount, s.first_low)
	if abs(balance) <= epsilon then balance, residual = 0, nil end
	local average = balance / 6
	-- Refuse a one-off withdrawal, reversals or a sharp change in cadence.
	-- One unit of slack allows steady discrete low-volume item transfers.
	local slack = unit.quality and 1 or M.fluid_epsilon
	s.stable = balance < 0 and s.high <= epsilon and
		s.high - s.low <= max(0.65 * -average, slack) and s.low >= 2 * average - epsilon
	s.balance, s.balance_low = balance, residual
	s.finished, s.finished_amount, s.finished_low = tick, amount, low
	if s.temp_complete and temperature ~= nil then
		s.temperature_change = temperature - s.first_temp
	else s.temperature_change = nil end
	if reading.above(s.pending_peak, s.pending_low, s.peak, s.peak_low) then
		s.peak, s.peak_low = s.pending_peak, s.pending_low
	end
	s.pending_peak, s.pending_low = amount, low
	start(s, tick, amount, temperature, low)
end

function M.estimate(s, tick, amount, epsilon, low)
	if not (s and s.finished and tick - s.finished < length + tick_step) then return 'measuring' end
	if s.balance >= 0 or amount <= epsilon then return nil end
	if not s.stable then return 'unstable' end
	local elapsed = tick - s.finished
	local expected = -s.balance * elapsed / length
	local actual = reading.delta(s.finished_amount, s.finished_low, amount, low)
	if actual < -max(epsilon, -s.balance * 0.05) or actual - expected > max(epsilon, -s.balance / 3) or
		(elapsed >= step and abs(actual - expected) > max(epsilon, expected * 0.75, -s.balance / 12)) then
		return 'unstable'
	end
	local remaining = amount * 60 / -s.balance
	if remaining >= 60 * 60 * 24 * 100 then return 'long' end
	return 'time', max(5, floor(remaining / 5 + 0.5) * 5)
end

return M
