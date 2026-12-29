-- Prismatic Belts, Kirazy (MIT). Match the current source, not a rounded
-- string key. Speed is stable inside our data-updates pass; artwork is not.
local art = require("__prismatic-belts__.prototypes.belt-icons")
local sheets = require("__prismatic-belts__.prototypes.sheets")
local kinds = { "splitter", "lane-splitter", "underground-belt", "loader-1x1", "loader" }
local by_speed
local M = {}

local function equal(a, b)
	return a == b or (type(a) == "table" and type(b) == "table" and table.compare(a, b))
end

local function same_color(a, b)
	if a == b then return true end
	if not a or not b then return false end
	local ar, ag, ab, aa = sheets.rgba(a)
	local br, bg, bb, ba = sheets.rgba(b)
	return ar == br and ag == bg and ab == bb and aa == ba
end

local function origin(layer)
	local x, y = layer.x or 0, layer.y or 0
	if x == 0 and y == 0 and layer.position then return layer.position[1], layer.position[2] end
	return x, y
end

local function size(layer)
	if type(layer.size) == "table" then return layer.size[1], layer.size[2] end
	return layer.size or layer.width, layer.size or layer.height
end

local function same_animation(a, b)
	if a == b then return true end
	if not (a and b) then return false end
	local la, lb = a.layers, b.layers
	if la or lb then
		if not (la and lb) or #la ~= #lb then return false end
		for i = 1, #la do
			if not same_animation(la[i], lb[i]) then return false end
		end
		return true
	end
	if a.filename ~= b.filename or not equal(a.filenames, b.filenames) or not equal(a.stripes, b.stripes) then return false end
	if not (a.filename or a.filenames or a.stripes) then return false end
	local ax, ay = origin(a)
	local bx, by = origin(b)
	local aw, ah = size(a)
	local bw, bh = size(b)
	return ax == bx and ay == by and aw == bw and ah == bh
		and (a.line_length or 0) == (b.line_length or 0) and (a.frame_count or 1) == (b.frame_count or 1)
		and (a.direction_count or 1) == (b.direction_count or 1) and a.slice == b.slice
		and a.lines_per_file == b.lines_per_file and equal(a.frame_sequence, b.frame_sequence)
		and (a.scale or 1) == (b.scale or 1) and equal(a.shift, b.shift)
		and (a.repeat_count or 1) == (b.repeat_count or 1) and (a.animation_speed or 1) == (b.animation_speed or 1)
		and (a.blend_mode or "normal") == (b.blend_mode or "normal")
		and (a.tint_as_overlay or false) == (b.tint_as_overlay or false) and same_color(a.tint, b.tint)
end

local function consider(entity, source, replacement, icon_inputs)
	local current = entity.belt_animation_set
	if current and same_animation(source, current.animation_set) then
		entity.belt_animation_set = replacement
		if icon_inputs then art.patch_loader(entity, icon_inputs) end
	end
end

-- Only the updates pass needs buckets. Service its first belt while building
-- them; a one-off API call walks the live groups without storing a snapshot.
-- Neither the replacement nor the AAI insert adds entities or changes speed.
local function scan(speed, source, replacement, icon_inputs)
	if by_speed == false then by_speed = {} end
	for _, kind in ipairs(kinds) do
		local group = data.raw[kind]
		if group then
			for _, entity in pairs(group) do
				local key = entity.speed or false
				if by_speed then
					local bucket = by_speed[key]
					if not bucket then bucket = {}; by_speed[key] = bucket end
					bucket[#bucket + 1] = entity
				end
				if key == speed then consider(entity, source, replacement, icon_inputs) end
			end
		end
	end
end

-- false: pass started but no belt has requested the index yet.
function M.begin_pass() by_speed = false end
function M.end_pass() by_speed = nil end

function M.apply(belt, replacement, icon_inputs)
	local old = belt.belt_animation_set
	if not (old and old.animation_set) then
		error("Не удалось определить идентификатор набора анимации конвейера для конвейера '" .. belt.name .. "'.")
	end
	belt.belt_animation_set = replacement
	local speed = belt.speed or false
	if not by_speed then return scan(speed, old.animation_set, replacement, icon_inputs) end
	local candidates = by_speed[speed]
	if not candidates then return end
	for _, entity in ipairs(candidates) do
		consider(entity, old.animation_set, replacement, icon_inputs)
	end
end

function M.force(belt, targets)
	if not targets then return end
	for _, target in pairs(targets) do
		local group = data.raw[target.type_name]
		local entity = group and group[target.name]
		if entity then entity.belt_animation_set = belt.belt_animation_set end
	end
end

return M
