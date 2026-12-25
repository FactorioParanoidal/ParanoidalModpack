-- Shared colour wheel for the RGB sprite atlas. The five original inks are exact anchors.
local M = {}
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local steps = 72 -- each gap on the wheel is at most five degrees

local function hsv(hex, ink)
	local r, g, b = tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)
	local hi = max(r, g, b)
	local spread = hi - min(r, g, b)
	local h = (hi == r and (g - b) / spread or hi == g and 2 + (b - r) / spread or 4 + (r - g) / spread) / 6
	return {h = h % 1, s = spread / hi, v = hi, ink = ink}
end

local function rgb(h, s, v)
	local sector = (h % 1) * 6
	local index = floor(sector)
	local t = sector - index
	local lo, falling, rising = v * (1 - s), v * (1 - t * s), v * (1 - (1 - t) * s)
	local r, g, b
	if index == 0 then r, g, b = v, rising, lo
	elseif index == 1 then r, g, b = falling, v, lo
	elseif index == 2 then r, g, b = lo, v, rising
	elseif index == 3 then r, g, b = lo, falling, v
	elseif index == 4 then r, g, b = rising, lo, v
	else r, g, b = v, lo, falling end
	return string.format("%02x%02x%02x", floor(r + 0.5), floor(g + 0.5), floor(b + 0.5))
end

function M.phase(amount, fluid)
	local start = fluid and 102400 or 1024
	-- The first turn starts at zero; later turns span one doubling each.
	if amount < start then return amount / start end
	-- Mantissa of N/start: [1, 2) after rescaling. Wraps exactly at each doubling.
	local mantissa = math.frexp(amount / start)
	return 2 * mantissa - 1
end

function M.build(inks, first, last)
	local anchors, start, stops = {}, {}, {}
	for ink = first, last do
		local color = hsv(inks[ink], ink)
		anchors[#anchors + 1], start[ink] = color, color.h
	end
	table.sort(anchors, function(a, b) return a.h < b.h end)
	for i, source in ipairs(anchors) do
		local dest = anchors[i % #anchors + 1]
		local span = dest.h - source.h + (i == #anchors and 1 or 0)
		local segments = ceil(span * steps)
		stops[#stops + 1] = source
		for k = 1, segments - 1 do
			local t = k / segments
			local h = source.h + span * t
			local ink = #inks + 1
			inks[ink] = rgb(h, source.s + (dest.s - source.s) * t, source.v + (dest.v - source.v) * t)
			stops[#stops + 1] = {h = h, ink = ink}
		end
	end
	local origin = stops[1].h
	stops[#stops + 1] = {h = origin + 1, ink = stops[1].ink}

	return function(ink, phase)
		local anchor = start[ink]
		if phase == 0 or not anchor then return ink end
		local h = origin + (anchor - origin + phase) % 1
		local low, high = 1, #stops
		while high - low > 1 do
			local middle = floor((low + high) / 2)
			if h < stops[middle].h then high = middle else low = middle end
		end
		local a, b = stops[low], stops[high]
		return h - a.h <= b.h - h and a.ink or b.ink
	end
end

return M
