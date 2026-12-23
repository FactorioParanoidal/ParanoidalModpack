-- Geometry shared by the repair and the shield side: chunk keys and the rectangles of the ring
-- between two squares around one centre (a range change touches only that ring).
local A = {}

local CHUNK = 32
local OFF, SPAN = 131072, 262144 -- chunk coordinates within +-2^17 (+-4 M tiles), surface indices below 2^17
local floor = math.floor

A.CHUNK = CHUNK

-- Keep existing numeric keys within the exact 17 + 18 + 18 bit domain.
-- Surface indices are uint32; never alias adjacent chunks beyond that domain.
function A.key(surface_index, cx, cy)
	if surface_index >= OFF or cx < -OFF or cx >= OFF or cy < -OFF or cy >= OFF then
		return surface_index .. ':' .. cx .. ':' .. cy
	end
	return (surface_index * SPAN + cx + OFF) * SPAN + cy + OFF
end

function A.chunk_key(surface_index, x, y)
	return A.key(surface_index, floor(x / CHUNK), floor(y / CHUNK))
end

-- Rectangles {{x1, y1}, {x2, y2}} that cover the ring between the squares +-r_in and +-r_out around
-- (x, y); r_in < 0: the whole square +-r_out. Every entity whose centre lies in the ring (or whose box
-- reaches into it) intersects one of them.
function A.ring(x, y, r_in, r_out)
	if r_in < 0 then
		return {{{x - r_out, y - r_out}, {x + r_out, y + r_out}}}
	end
	return {
		{{x - r_out, y - r_out}, {x + r_out, y - r_in}},
		{{x - r_out, y + r_in}, {x + r_out, y + r_out}},
		{{x - r_out, y - r_in}, {x - r_in, y + r_in}},
		{{x + r_in, y - r_in}, {x + r_out, y + r_in}},
	}
end

return A
