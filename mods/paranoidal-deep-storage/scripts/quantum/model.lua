-- Pure observation and number scales, shared by the mod and its atlas preview.
local reading = require "scripts.amount"
local M = {sample_period = 12, rate_window = 60, history_window = 480}
local floor, log, min, max, abs = math.floor, math.log, math.min, math.max, math.abs
local HUGE = 1.7976931348623157e308
local log2 = log(2)

function M.finite_stock(n)
	if not n or n ~= n or n < 0 then return 0 end
	return min(n, HUGE)
end

function M.magnitude(n)
	return log(1 + n) / log2
end

local logarithm = {[2]=log2}
local fibonacci
local function fib_table()
	if fibonacci then return fibonacci end
	fibonacci = {1, 2}
	while true do
		local i = #fibonacci
		local next_value = fibonacci[i] + fibonacci[i - 1]
		if next_value == math.huge then break end
		fibonacci[i + 1] = next_value
	end
	return fibonacci
end

function M.scale(amount, base)
	amount = M.finite_stock(amount)
	if amount == 0 then return nil, 0 end
	if amount < 1 then return nil, amount end
	if base == "fib" then
		local fibonacci = fib_table()
		local lo, hi = 1, #fibonacci
		while lo < hi do
			local mid = floor((lo + hi + 1) / 2)
			if amount >= fibonacci[mid] then lo = mid else hi = mid - 1 end
		end
		local lower, upper = fibonacci[lo], fibonacci[lo + 1]
		return lo + 1, upper and (amount - lower) / (upper - lower) or amount / lower - 1
	end
	-- Verify the boundary; log rounding alone can misclassify a power or its predecessor.
	local denom = logarithm[base]
	if not denom then denom=log(base);logarithm[base]=denom end
	local tier = floor(log(amount) / denom)
	local power = base ^ tier
	while power > amount do
		tier = tier - 1
		power = base ^ tier
	end
	while power * base <= amount do
		tier, power = tier + 1, power * base
	end
	return tier, min(1, log(amount / power) / denom)
end

local function hash(s, seed)
	for i = 1, #s do seed = (seed * 131 + string.byte(s, i)) % 65521 end
	return seed
end

function M.signature(name, subgroup, fluid)
	local class = hash(subgroup or (fluid and "fluid" or "item"), 1)
	local seed = hash(name or "", class)
	return {offset = class % 5, lobes = 3 + class % 4, twist = (seed % 13 - 6) / 6, seed = seed, fluid = fluid == true}
end

-- One record per *open view*. A missing sample is not a zero count. Changing material
-- starts a new trace; moving the same contents between the buffer and counter does not.
function M.observe(state, tick, identity, amount, epsilon, low)
	local history = state.history
	local last = history and history[#history]
	if not last or state.identity ~= identity or tick < last.tick or tick - last.tick > M.rate_window then
		state.identity = identity
		state.history = {{tick = tick, amount = amount, low = low}}
		state.rate, state.steady_since = nil, tick
		return true
	end
	if tick - last.tick < M.sample_period then return false end
	if last.amount ~= amount or last.low ~= low then
		state.steady_since = tick
	elseif not state.steady_since then
		-- An already open window from an older save has no equal-run timestamp.
		local i = #history
		while i > 1 and history[i-1].amount == amount and history[i-1].low == low do i = i-1 end
		state.steady_since = history[i].tick
	end
	local cutoff = tick - M.history_window
	while #history > 1 and history[2].tick <= cutoff do table.remove(history, 1) end
	history[#history + 1] = {tick = tick, amount = amount, low = low}
	local begin = history[1]
	for i = #history - 1, 2, -1 do
		if history[i].tick <= tick - M.rate_window then
			begin = history[i]
			break
		end
	end
	local delta = reading.delta(amount, low, begin.amount, begin.low)
	local rate = abs(delta) <= epsilon and 0 or delta * (60 / (tick - begin.tick))
	state.rate = max(-HUGE, min(HUGE, rate))
	return true
end

function M.transport(rate)
	local n = log(1 + abs(rate), 10)
	return min(2.1, 0.52 + 0.20 * n), min(3, 1 + floor(n / 1.8))
end

function M.power_marks(watts, charge)
	if not watts or watts ~= watts then watts = 0 end
	if not charge or charge ~= charge then charge = 0 end
	local teeth = watts > 0 and min(20, 1 + floor(log(1 + watts / 1e6, 2) * 4)) or 0
	return teeth, floor(teeth * max(0, min(charge, 1)) + 0.5)
end

return M
