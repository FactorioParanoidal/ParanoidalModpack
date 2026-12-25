-- Small projection helpers. Local stock detail uses the represented amount, not a clock or RNG.
local floor, fmod = math.floor, math.fmod
local M = {}

function M.gain(s, knee)
	return s.magnitude / (s.magnitude + knee)
end

function M.lerp(a, b, t)
	return a + (b - a) * t
end

-- Remainder is safe even near the largest finite double and also preserves fluid fractions.
function M.band(amount, span)
	return fmod(amount, span)
end

function M.digit(amount, base, place)
	local unit = base ^ place
	return floor(fmod(floor(amount), unit * base) / unit)
end

function M.stroke(p, at, steps, tone, dashed)
	local px, py = at(0)
	for i = 1, steps do
		local x, y = at(i / steps)
		if not dashed or i % 3 ~= 0 then p:line(px, py, x, y, tone) end
		px, py = x, y
	end
end

return M
