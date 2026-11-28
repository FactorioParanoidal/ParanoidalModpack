-- Isometric time terraces over a second, locally magnified trace of real deviations.
local model = require "scripts.quantum.model"
local Q = require "scripts.quantum.projection"
local M = {id = "timeline", base = 2, hue = 0, accent_shift = 4, history = true}
local max, abs, floor = math.max, math.abs, math.floor
local horizon = model.history_window

local function height(n)
	local m = model.magnitude(n)
	return 24 - (n > 0 and (1.5 + 11 * m / (m + 4)) or 0)
end

local function axis(p)
	p:line(4, 29, 51, 29, 1, true)
	for x = 4, 52, 6 do p:pixel(x, 34, 1) end
end

local function coordinates(value)
	local t = 1 - value.ago / horizon
	local x = 4 + 43 * t
	local y = height(value.n) + (t - 0.5) * 5.5
	local lean = value.n > 0 and Q.band(value.n, 8) or 0
	local w = 5 + 0.79 * lean
	return x, y, x + w, y - 2.5 - 0.83 * lean
end

local function slab(p, x, y, back_x, back_y, tone)
	p:line(x, y, back_x, back_y, tone)
	p:line(x + 1, y + 2, back_x + 1, back_y + 2, 1)
	p:line(x, y, x + 1, y + 2, 1)
	p:line(back_x, back_y, back_x + 1, back_y + 2, 1)
end

function M.draw(p, s, detail)
	axis(p)
	local points, range = {}, 1
	for _, value in ipairs(s.history) do
		local age = s.tick - value.tick
		if age > 0 and age <= horizon then
			points[#points + 1] = {ago = age, n = value.amount}
			range = max(range, abs(value.amount - s.amount))
		end
	end
	if #s.history == 0 and s.amount == 0 then return end -- awaiting a reading, not an invented zero
	points[#points + 1] = {ago = 0, n = s.amount}

	local ax, ay, bx, by, ago, station, zoom_y
	for _, value in ipairs(points) do
		local x, y, back_x, back_y = coordinates(value)
		local column = floor(x / 5)
		local adjacent = ago and ago - value.ago <= model.sample_period * 1.5
		p:pixel(x, y, 2)
		p:pixel(back_x, back_y, 1)
		if column ~= station or value.ago == 0 then
			slab(p, x, y, back_x, back_y, value.ago == 0 and 2 or 1)
			station = column
		end
		if adjacent then
			p:line(ax, ay, x, y, 2)
			p:line(bx, by, back_x, back_y, 1)
		end

		-- This second signal uses only measured deviation. The datum is current stock, not zero.
		local level = 29 - 4.5 * ((value.n - s.amount) / range)
		detail:pixel(x, level, 2)
		if adjacent then detail:line(ax, zoom_y, x, level, 2) end
		if abs(level - 29) >= 0.5 then detail:line(x, 29, x, level, 1, true) end
		ax, ay, bx, by, ago, zoom_y = x, y, back_x, back_y, value.ago, level
	end

	-- Accented shoulder on the newest terrace. Its shear is the fine part of the stock reading.
	if s.amount > 0 then
		detail:line(ax, ay, bx, by, 2)
		detail:line(bx, by, bx + 2, by - 1, 1)
		p:line(bx + 2, by - 1, bx + 4, by - 1, 1)
		p:line(bx + 4, by - 1, bx + 4, by + 2, 1)
	end
end

function M.route(t, lane, s)
	return 55 + lane * 1.7, 34 - t * (34 - height(s.amount) + 5)
end

return M
