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

local function coordinates(age, amount)
	local t = 1 - age / horizon
	local x = 4 + 43 * t
	local y = height(amount) + (t - 0.5) * 5.5
	local lean = amount > 0 and Q.band(amount, 8) or 0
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
	local history = s.history
	if #history == 0 and s.amount == 0 then return end -- awaiting a reading, not an invented zero
	-- Observations are chronological; the last point is always the live sample.
	local first, last, range = 1, #history, 1
	while first <= last and s.tick - history[first].tick > horizon do first = first + 1 end
	while last >= first and history[last].tick >= s.tick do last = last - 1 end
	for i = first, last do range = max(range, abs(history[i].amount - s.amount)) end

	local ax, ay, bx, by, ago, station, zoom_y
	for i = first, last + 1 do
		local point = i <= last and history[i]
		local age, amount = point and s.tick - point.tick or 0, point and point.amount or s.amount
		local x, y, back_x, back_y = coordinates(age, amount)
		local column = floor(x / 5)
		local adjacent = ago and ago - age <= model.sample_period * 1.5
		p:pixel(x, y, 2)
		p:pixel(back_x, back_y, 1)
		if column ~= station or age == 0 then
			slab(p, x, y, back_x, back_y, age == 0 and 2 or 1)
			station = column
		end
		if adjacent then
			p:line(ax, ay, x, y, 2)
			p:line(bx, by, back_x, back_y, 1)
		end

		-- This second signal uses only measured deviation. The datum is current stock, not zero.
		local level = 29 - 4.5 * ((amount - s.amount) / range)
		detail:pixel(x, level, 2)
		if adjacent then detail:line(ax, zoom_y, x, level, 2) end
		if abs(level - 29) >= 0.5 then detail:line(x, 29, x, level, 1, true) end
		ax, ay, bx, by, ago, zoom_y = x, y, back_x, back_y, age, level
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
