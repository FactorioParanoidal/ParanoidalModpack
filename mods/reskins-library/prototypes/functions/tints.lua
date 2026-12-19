-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library
--
-- See LICENSE.md in the project directory for license information.
-- Adapted from Maxreader; formulas: https://en.wikipedia.org/wiki/HSL_and_HSV

local lib = reskins.lib

-- A missing alpha is opaque in both normalized and byte colors.
local function components(tint)
	local r, g, b = tint.r or tint[1] or 0, tint.g or tint[2] or 0, tint.b or tint[3] or 0
	local alpha = tint.a or tint[4]
	local divisor = math.max(r, g, b, alpha or 0) > 1 and 255 or 1
	local hi, lo = math.max(r, g, b), math.min(r, g, b)
	local range = hi - lo
	local hue = 0
	if range > 0 then
		if hi == r then
			hue = ((g - b) / range * 60) % 360
		elseif hi == g then
			hue = (2 + (b - r) / range) * 60
		else
			hue = (4 + (r - g) / range) * 60
		end
	end
	return hue, hi / divisor, lo / divisor, alpha and alpha / divisor or 1
end

function lib.RGBtoHSV(tint)
	local h, hi, lo, a = components(tint)
	return { h = h, s = hi == 0 and 0 or (hi - lo) / hi, v = hi, a = a }
end

function lib.RGBtoHSL(tint)
	local h, hi, lo, a = components(tint)
	local l = (hi + lo) / 2
	local s = hi == lo and 0 or (hi - lo) / (1 - math.abs(2 * l - 1))
	return { h = h, s = s, l = l, a = a }
end

function lib.HSVtoRGB(tint)
	local h, v, chroma = tint.h / 60, tint.v, tint.v * tint.s
	local function channel(n)
		local k = (n + h) % 6
		return v - chroma * math.max(math.min(k, 4 - k, 1), 0)
	end
	return { r = channel(5), g = channel(3), b = channel(1), a = tint.a or 1 }
end

function lib.HSLtoRGB(tint)
	local h, l = tint.h / 30, tint.l
	local x = tint.s * math.min(l, 1 - l)
	local function channel(n)
		local k = (n + h) % 12
		return l - x * math.max(math.min(k - 3, 9 - k, 1), -1)
	end
	return { r = channel(0), g = channel(8), b = channel(4), a = tint.a or 1 }
end
