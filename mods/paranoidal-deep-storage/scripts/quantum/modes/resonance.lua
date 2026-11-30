-- Each orbit is a modular dial with a prime number of stops. The stations read N modulo p.
local M = {id = "resonance", base = 5, hue = 4}
local min, floor, cos, sin, pi = math.min, math.floor, math.cos, math.sin, math.pi
local fmod = math.fmod -- `%` in Lua 5.2 can overflow the quotient product for very large doubles.
local primes = {3, 5, 7, 11, 13, 17, 19, 23}

function M.empty(p)
	p:ring(31, 18, 21, 12, 1, true)
	p:diamond(31, 18, 4, 3)
end

local function orbits_at(s) return min(#primes, 1 + (s.tier or 0)) end

function M.shape_key(s)
	-- Keep the radius quantized, but a newly unlocked dial is an exact datum.
	return floor(s.magnitude * 512) * (#primes + 1) + orbits_at(s)
end

function M.draw(p, s)
	local orbits = orbits_at(s)
	local magnitude = floor(s.magnitude * 512) / 512
	local g = magnitude / (magnitude + 7)
	local aspect = 0.52 + 0.05 * s.signature.twist
	local angle_offset = s.signature.twist * 0.65
	s.orbit_data={}
	for i = 1, orbits do
		local prime = primes[i]
		local r = 6 + (19 + 5 * g) * (i - 1) / (#primes - 1)
		p:ring(31, 18, r, r * aspect, 1, i ~= orbits)
		for j = 0, prime - 1 do
			local a = j / prime * 2 * pi - pi / 2 + angle_offset
			p:pixel(31 + (r + 2) * cos(a), 18 + (r * aspect + 2) * sin(a))
		end
		s.orbit_data[i]={prime=prime,r=r,aspect=aspect,offset=angle_offset}
	end
	p:star(31, 18, 2)
end

function M.mark(p,s,g)
	local n=floor(s.amount)
	local px,py=31,18
	local orbits=g.orbit_data or {}
	for i,v in ipairs(orbits) do
		local a=fmod(n,v.prime)/v.prime*2*pi-pi/2+v.offset
		local x,y=31+v.r*cos(a),18+v.r*v.aspect*sin(a)
		p:line(px,py,x,y,1);p:star(x,y,i==#orbits and 2 or 1)
		px,py=x,y
	end
end

function M.route(t, lane, s)
	local angle = (t + lane / 3) * pi * 1.6 + s.signature.twist
	return 31 + (28 - 24 * t) * cos(angle), 18 + (14 - 12 * t) * sin(angle)
end

return M
