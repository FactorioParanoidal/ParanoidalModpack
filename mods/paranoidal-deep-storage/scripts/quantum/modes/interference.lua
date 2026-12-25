-- Sample a standing interference field, not particles. Only the wavefront tracer advances in time.
local model = require "scripts.quantum.model"
local M = {id = "interference", base = 2, hue = 4, quantized = 512}
local cos, sqrt, sin, pi = math.cos, math.sqrt, math.sin, math.pi
local ceil, floor, max, min = math.ceil, math.floor, math.max, math.min
local attenuation = 128
-- One column per half-pixel. Overwrite the entire active range before use;
-- only the resulting raster leaves this synchronous draw.
local normal_x, left_squared, right_squared = {}, {}, {}

function M.empty(p)
	p:ring(31, 18, 15, 8, 1, true)
	p:pixel(27, 18)
	p:pixel(35, 18)
end

function M.draw(p, s)
	-- Only the field reads the attenuated amount. Colour, labels and flow use real stock.
	local amount = s.amount / attenuation
	local magnitude = model.magnitude(amount)
	local _, fraction = model.scale(amount, M.base)
	local g = magnitude / (magnitude + 7)
	local rx, ry = 5 + 25 * g, 4 + 17 * g
	local gap = 2 + 10 * g
	local stretch = 1.25 + 0.13 * s.signature.lobes
	local detune = s.signature.twist * 0.9 + fraction * 0.65
	local frequency = 1.14 + 0.50 * g
	-- No point outside this rectangle can pass the ellipse test below.
	local left, right = max(2, ceil((31 - rx)*2)/2), min(61, floor((31 + rx)*2)/2)
	for column = left*2, right*2 do
		local u = column/2-31
		normal_x[column], left_squared[column], right_squared[column] = (u/rx)^2, (u+gap)^2, (u-gap)^2
	end
	-- Both distances and the envelope depend on v² only. The clipping
	-- interval [2,34] has the same centre as the wave sources.
	for y = max(2, ceil((18 - ry)*2)/2), 18, 0.5 do
		local v = y-18
		local normal_y, y2 = (v/ry)^2, (v*stretch)^2
		for column = left*2, right*2 do
			local bound = normal_x[column] + normal_y
			if bound <= 1 then
				local a = sqrt(left_squared[column] + y2)
				local b = sqrt(right_squared[column] + y2)
				local amplitude = (cos(a * frequency) + cos(b * frequency + detune)) * (1 - 0.44 * bound)
				if amplitude > 0.54 then
					local tone = amplitude > 1.2 and 2 or 1
					p:pixel(column/2, y, tone)
					if y ~= 18 then p:pixel(column/2, 36-y, tone) end
				end
			end
		end
	end
	p:star(31 - gap, 18, 1)
	p:star(31 + gap, 18, 1)
end

function M.route(t, lane)
	local a = (lane * 0.77 + t * 1.20) * pi
	return 31 + (28 - 22 * t) * cos(a), 18 + (14 - 10 * t) * sin(a)
end

return M
