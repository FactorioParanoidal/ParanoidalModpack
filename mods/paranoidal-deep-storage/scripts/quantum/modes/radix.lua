-- Real positional weights. 100 illuminates weights 64, 32 and 4, not 100 GUI objects.
local M = {id = "radix", base = 2, hue = 3}
local floor, max = math.floor, math.max
local slots = 24
local Paint=require "scripts.quantum.paint"
local glyphs,scaffold={},nil

local function position(i)
	local row = floor(i / 8)
	return 55 - (i % 8) * 7, 27 - row * 9
end

local function carrier(p)
	if not scaffold then
		local shape=Paint.new(36)
		for i = 0, slots - 1 do
			local x, y = position(i)
			shape:pixel(x,y)
			if i%8==7 then shape:line(x-4,y-3,x-4,y+3) end
		end
		scaffold=shape.patterns
	end
	p:merge(scaffold)
end

function M.empty(p) carrier(p) end

-- Only the 24 displayed bits and the overflow notch affect geometry. Colour,
-- label and flow still use the original, unrounded stock.
function M.shape_key(s)
	local low = max(0, (s.tier or 0) - slots + 1)
	return floor(s.amount / 2 ^ low) + (low > 0 and 2 ^ slots or 0)
end

function M.draw(p, s)
	carrier(p)
	local key = M.shape_key(s)
	local overflow = key >= 2 ^ slots
	local bits = overflow and key - 2 ^ slots or key
	for i = 0, slots - 1 do
		local x, y = position(i)
		if bits % 2 == 1 then
			local variant=s.signature.lobes%2
			local key=i*2+variant
			if not glyphs[key] then
				local shape=Paint.new(36)
				shape:diamond(x,y,2+variant,3,2);shape:pixel(x,y,2)
				if i<slots-1 then shape:line(x-6,y,x-3,y,1,true) end
				glyphs[key]=shape.patterns
			end
			p:merge(glyphs[key])
		end
		bits = floor(bits / 2)
	end
	if overflow then
		p:line(59, 25, 61, 27)
		p:line(61, 27, 59, 29)
	elseif s.amount < 1 then
		p:pixel(57, 30, 2) -- a fluid fraction is not rounded into a set bit
	end
end

function M.route(t, lane)
	return 61 - 53 * t, 31 - 9 * ((lane - 1) % 3)
end

return M
