-- Pure raster composition. The GUI and the catalogue consume the same tile IDs.
local atlas = require "scripts.quantum.atlas"
local model = require "scripts.quantum.model"
local Paint = require "scripts.quantum.paint"
local max = math.max
local M = {}
local field_height = atlas.height - 4

function M.describe(mode, amount, signature, tick, history)
	amount = model.finite_stock(amount)
	local tier, fraction = model.scale(amount, mode.base)
	local description = {amount = amount, tier = tier, fraction = fraction, magnitude = model.magnitude(amount),
		signature = signature, tick = tick, history = history}
	if mode.prepare then description.detail = mode.prepare(amount, description.magnitude) end
	return description
end

-- Dark bezel and instrument marks are independent of the material geometry.
local empty = {}
local bezel = Paint.new()
for _, x in ipairs({1, 62}) do
	local dx = x == 1 and 1 or -1
	for _, y in ipairs({1, 35}) do
		local dy = y == 1 and 1 or -1
		bezel:line(x, y, x + dx * 4, y)
		bezel:line(x, y, x, y + dy * 3)
	end
end
for x = 7, 57, 5 do bezel:pixel(x, 35) end
local bezel_tiles = bezel:tiles(atlas.vacuum)

local function framed(tiles)
	-- One ink per tile: retain the combined geometry, but keep the bezel's ink
	-- where material and a datum mark happen to share the same tile.
	return bezel:tiles(atlas.vacuum, tiles, tiles)
end

-- The frame only depends on structural geometry and pigments. Leave exact
-- marks as sparse overrides, so changing one does not touch the whole frame.
local function same_signature(a,b)
	return a==b or (a.seed==b.seed and a.twist==b.twist and a.offset==b.offset and a.lobes==b.lobes and a.fluid==b.fluid)
end

function M.layers(mode, description, previous, pass)
	local amount = description.amount
	-- 128 structural samples per doubling. Fine seams use the exact unquantized input.
	-- This is a procedural scale step, not a raster-template approximation.
	local steps = type(mode.quantized)=="number" and mode.quantized or 128
	local key = mode.shape_key and mode.shape_key(description) or (mode.quantized and math.floor(description.magnitude * steps)) or description
	local cache = previous
	if not cache or cache.mode ~= mode.id or cache.key ~= key or cache.signature ~= description.signature or cache.empty ~= (amount == 0) then
		local shape = description
		if mode.quantized then
			shape = {}
			for k,v in pairs(description) do shape[k]=v end
			shape.amount = model.finite_stock(2^(key/steps)-1)
			shape.magnitude = key/steps
			shape.tier,shape.fraction = model.scale(shape.amount,mode.base)
		end
		local material, detail
		local other = pass and mode.shared_shape and pass[mode]
		if other and other.key==key and other.empty==(amount==0) and same_signature(other.signature,description.signature) then
			material,detail,shape = other.material,other.detail,other.shape
		else
			if mode.shared_shape then
				-- An opted-in generator only sees its preparation and immutable material signature.
				-- Its finished masks and landmarks contain no viewer or observation history.
				shape = {detail=description.detail, signature=description.signature}
			end
			material,detail = Paint.new(field_height),Paint.new(field_height)
			if amount == 0 and not mode.history then mode.empty(material)
			else mode.draw(material, shape, detail, pass, cache and cache.mode==mode.id and cache.shape or nil) end
		end
		cache = {mode=mode.id,key=key,signature=description.signature,material=material,detail=detail,shape=shape,empty=amount==0}
	end
	if pass and mode.shared_shape then pass[mode] = cache end
	local ink = amount > 0 and (2 + (mode.hue + description.signature.offset) % 5) or atlas.vacuum
	local phase = atlas.phase(amount, description.signature.fluid)
	local pigment = atlas.rotate(ink, phase)
	local accent = ink == atlas.vacuum and ink or 2 + (ink - 2 + (mode.accent_shift or 0)) % 5
	accent = atlas.rotate(accent, phase)
	if cache.pigment ~= pigment or cache.accent ~= accent then
		local tiles = cache.material:tiles(pigment)
		cache.colored = cache.detail:tiles(accent, tiles, tiles)
		local frame = tiles
		if mode.mark and amount~=0 then
			frame = {}
			for k,v in pairs(tiles) do frame[k]=v end
		end
		cache.frame = framed(frame)
		cache.pigment,cache.accent = pigment,accent
	end
	if not mode.mark or amount==0 then return cache.frame,cache,empty end

	local mark = Paint.new(field_height)
	local material_mark = mode.mark_material and Paint.new(field_height) or nil
	mode.mark(mark,description,cache.shape,material_mark)
	local overrides = {}
	if material_mark then material_mark:tiles(pigment,overrides,cache.colored) end
	mark:tiles(accent,overrides,overrides,cache.colored)
	for k,id in pairs(overrides) do
		local datum = bezel_tiles[k]
		if datum then
			local mask = bit32.bor(atlas.pattern(id),atlas.pattern(datum))
			id = atlas.tile(atlas.vacuum,mask,atlas.exposure(id)==1 or atlas.exposure(datum)==1)
			overrides[k] = id
		end
		if id==cache.frame[k] then overrides[k]=nil end
	end
	return cache.frame,cache,overrides
end

-- Flat composition for the catalogue and the pure renderer tests.
function M.base(mode, description, previous)
	local frame,cache,mark = M.layers(mode,description,previous)
	if mark==empty then return frame,cache end
	local tiles = {}
	for k,v in pairs(frame) do tiles[k]=v end
	for k,v in pairs(mark) do tiles[k]=v end
	return tiles,cache
end

local dim, bright = {}, {}
function M.power(teeth, lit)
	-- Adjacent teeth occupy disjoint tiles. Keep only the twenty reusable pairs
	-- here; the current window owns charge levels at its current demand.
	local tiles={}
	for i=1,teeth do
		if not dim[i] then
			local x,p=2+i*3,Paint.new()
			p:line(x,37.5,x,38.5,1);dim[i]=p:tiles(atlas.power)
			p:line(x-.5,37.5,x+.5,37.5,2);bright[i]=p:tiles(atlas.power)
		end
		for k,id in pairs(i<=lit and bright[i] or dim[i]) do tiles[k]=id end
	end
	return tiles
end

function M.motion(mode, description, rate, phase, base, lanes, mark)
	if not rate or rate == 0 then return empty end
	if not lanes then local _, count = model.transport(rate); lanes=count end
	local ink = rate > 0 and atlas.ingress or atlas.egress
	local p = Paint.new(field_height)
	local function path(t, lane)
		return mode.route(rate > 0 and t or (1 - t), lane, description)
	end
	for i = 1, lanes do
		local t = (phase + (i - 1) / lanes) % 1
		local x, y = path(t, i)
		local a, b = path(max(0, t - 0.10), i)
		p:line(a, b, x, y, 1)
		p:star(x, y, 1)
	end
	for key in pairs(p.patterns) do
		if bezel_tiles[key] then p.patterns[key] = nil end
	end
	return p:tiles(ink, nil, mark, base)
end

return M
