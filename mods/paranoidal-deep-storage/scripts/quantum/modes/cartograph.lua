-- An engraved address map: the leading digits give the scale, the last page gives the local route.
local Q = require "scripts.quantum.projection"
local M = {id = "cartograph", base = 9, hue = 4, accent_shift = 2}
local floor, max = math.floor, math.max

-- Peano order. Reflections keep both the endpoints and the seams of successive blocks adjacent.
local function peano(inner, size)
	local result = {}
	for row = 0, 2 do
		for step = 0, 2 do
			local forward = row % 2 == 0
			local column = forward and step or 2 - step
			for _, point in ipairs(inner) do
				local u = forward and point[1] or size - 1 - point[1]
				local v = step % 2 == 0 and point[2] or size - 1 - point[2]
				result[#result + 1] = {column * size + u, row * size + v}
			end
		end
	end
	return result
end

local digits = peano({{0, 0}}, 1)
local nodes = peano(digits, 3)
local page_size = #nodes

local function project(u, v)
	return 35 + 2.76 * u + 0.36 * v, 8 + 2.56 * v - 0.41 * u
end

local function progress(n)
	local r = Q.band(n, page_size)
	-- Keep a full page on the boundary; the first new address opens the next one.
	return n > 0 and r == 0 and page_size or r
end

local function position(address)
	local i = floor(address)
	local a, b = nodes[i + 1], nodes[i + 2]
	local u, v = a and a[1] or -1, a and a[2] or 0
	local t = address - i
	return project(Q.lerp(u, b and b[1] or u, t), Q.lerp(v, b and b[2] or v, t))
end

local function edge(p, u, v, x, y, tone, dashed)
	local ax, ay = project(u, v)
	local bx, by = project(x, y)
	p:line(ax, ay, bx, by, tone, dashed)
end

local function sheet(p, turned)
	edge(p, -0.5, -0.65, 8.5, -0.65, 1)
	edge(p, 8.5, -0.65, 8.5, 8.55, 1)
	edge(p, 8.5, 8.55, -0.5, 8.55, 1)
	edge(p, -0.5, 8.55, -0.5, -0.65, 1)
	if turned then
		edge(p, 8.92, 0, 8.92, 9.13, 1)
		edge(p, 8.92, 9.13, -0.1, 9.13, 1)
	end
	for _, k in ipairs({2.5, 5.5}) do
		edge(p, k, -0.2, k, 8.2, 1, true)
		edge(p, -0.2, k, 8.2, k, 1, true)
	end
end

-- The three large terraces show the leading base-nine digits, not the page number.
local function terrace(p, row, amount)
	local y = 6 + 10 * row
	p:line(4, y, 23, y - 2, 1)
	p:line(23, y - 2, 30, y + 4, 1)
	p:line(30, y + 4, 11, y + 6, 1)
	p:line(11, y + 6, 4, y, 1)
	if amount == nil then return end
	for i, point in ipairs(digits) do
		local x = 8 + 6 * point[1] + 3 * point[2]
		local z = y + 2.0 * point[2] - 0.62 * point[1]
		if i <= amount then p:line(x - 1, z, x + 1, z, 2) else p:pixel(x, z, 1) end
	end
end

function M.empty(p)
	for row = 0, 2 do terrace(p, row) end
	sheet(p, false)
	for i = 0, 8 do p:pixel(35 + 2.8 * i, 32, 1) end
end

function M.shape_key(s)
	local tier=s.tier or -1
	local low=max(0,tier-2)
	return tier..":"..string.format("%.0f",floor(s.amount/9^low))..":"..tostring(s.amount>page_size)
end

function M.draw(p, s)
	local n = s.amount
	for row = 0, 2 do
		local place = (s.tier or -1) - row
		terrace(p, row, place >= 0 and Q.digit(n, 9, place) or nil)
	end
	sheet(p, n > page_size)
	for i=0,8 do p:pixel(35+2.8*i,32,1) end
end

function M.mark(detail,s)
	local n=s.amount
	local value = progress(n)
	local page = floor(Q.band(n, page_size * 9) / page_size)
	if value == page_size then page = (page + 8) % 9 end
	for i = 0, 8 do
		local x = 35 + 2.8 * i
		if i < page then detail:pixel(x, 32, 1)
		elseif i == page then detail:line(x - 1, 32, x + 1, 32, 2)
		end
	end

	local last = value - 1
	local px, py = position(-1)
	for i = 0, floor(last) do
		local x, y = position(i)
		detail:line(px, py, x, y, i > last - 3 and 2 or 1)
		px, py = x, y
	end
	local x, y = position(last)
	detail:line(px, py, x, y, 2)
	-- A small cut in the plate, not a moving or pulsing transport marker.
	detail:star(x, y, 1)
end

function M.route(t, lane, s)
	-- A pulse follows the last few legs of the written route: no diagonal across the whole page.
	local last = progress(s.amount) - 1
	local address = Q.lerp(max(-1, last - 6), last, t)
	local x, y = position(address)
	return x, y + (lane - 1) * 0.35
end

return M
