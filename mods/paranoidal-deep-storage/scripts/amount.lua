-- A reading is a rounded finite number and an optional signed low part.
-- Keep the usual scalar fast path. Never make a stock transfer from a reading.
local M = {boundary = 2^53}
local max_digits = string.format("%.0f", M.boundary - 1)

-- Common exact conversion for scaled archive thresholds and legacy item tags.
-- The callers intentionally accept different input grammars. Check the range
-- and discarded digits before converting even a single digit to a double.
function M.integer(whole, fraction, exponent)
	if not exponent then return nil end
	local digits = (whole .. fraction):gsub("^0+", "")
	if digits == "" then return 0 end
	local shift = exponent - #fraction
	local size = #digits + shift
	if size < 1 or size > #max_digits then return nil end
	if shift < 0 and digits:find("[1-9]", size + 1) then return nil end
	digits = digits:sub(1, size) .. string.rep("0", math.max(0, shift))
	if size == #max_digits and digits > max_digits then return nil end
	return tonumber(digits)
end

-- Error-free sum of two finite doubles (provided the sum does not overflow).
function M.two_sum(a, b)
	local sum = a + b
	local step = sum - a
	return sum, (a - (sum - step)) + (b - step)
end

-- Only the native inventory can take an exact item counter beyond 2^53-1.
-- In that case the counter and sum are close; their subtraction is exact.
function M.items(counter, physical)
	local total = counter + physical
	if total < M.boundary then return total end
	local low = (counter - total) + physical
	return total, low ~= 0 and low or nil
end

-- Use the same normalization for the fluid bank and the view of bank + tank.
function M.volume(counter, physical, residual)
	if not residual and (counter == 0 or physical == 0) then return counter + physical, nil end
	local total, low = M.two_sum(counter, physical)
	if residual then low = low + residual end
	if low ~= 0 then total, low = M.two_sum(total, low) end
	return total, low ~= 0 and low or nil
end

-- Combining two compensated banks can overflow even with finite high words.
-- Return nothing on failure so a clone never partially changes the recipient.
function M.merge_volume(counter, residual, incoming, tail)
	if counter + incoming == math.huge then return nil end
	local total, low = M.volume(counter, incoming, residual)
	if tail then total, low = M.volume(total, tail, low) end
	if total >= 0 and total < math.huge then return total, low end
end

function M.above(n, low, previous, prior_low)
	return n > previous or (n == previous and (low or 0) > (prior_low or 0))
end

function M.delta(n, low, previous, prior_low)
	if not low and not prior_low and n < M.boundary and previous < M.boundary then return n - previous end
	return M.volume(n, -previous, (low or 0) - (prior_low or 0))
end

return M
