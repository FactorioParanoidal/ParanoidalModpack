-- Copyright (c) 2024 Kirazy. Part of Artisanal Reskins: Bob's Mods. See LICENSE.md.
if not (reskins.bobs and reskins.bobs.triggers.mining.entities) then return end
local family = require("__reskins-bobs__.prototypes.functions.mining-family")
local lib = reskins.lib
local root = "__reskins-bobs__/graphics/entity/mining/pumpjack/"
local tiers = { pumpjack = { tier = 1, prog_tier = 2 } }
for i = 1, 3 do tiers["bob-pumpjack-" .. i] = { tier = i + 1, prog_tier = i + 2 } end
for i = 1, 4 do tiers["bob-water-miner-" .. i] = { tier = i, water = true } end

local function remnants(name, water, tint)
	local corpse = data.raw.corpse[name .. "-remnants"]
	if not corpse then return end
	local function sprite(file)
		return {
			filename = root .. "remnants/" .. file .. ".png", width = 274, height = 284,
			direction_count = 1, shift = util.by_pixel(0, 3.5), scale = 0.5,
		}
	end
	local base = sprite(water and "water-pumpjack-remnants-base-baked" or "pumpjack-remnants-baked")
	local mask = sprite("pumpjack-remnants-mask")
	mask.tint, mask.blend_mode = tint, "additive"
	corpse.animation = make_rotated_animation_variations_from_sheet(2, { layers = { base, mask } })
end

local function horsehead(water, tint, speed)
	local function sprite(file, width, height, x, y)
		local sheet = family.layer(file, { width, height, x, y }, speed)
		sheet.repeat_count, sheet.line_length, sheet.frame_count = 6, 8, 40
		return sheet
	end
	-- The oil bake is one pixel wider than the mask; match its original centre.
	local head = water and sprite(root .. "water-pumpjack-horsehead-baked", 206, 202, -4, -24)
		or sprite(root .. "pumpjack-horsehead-baked", 207, 202, -4.25, -24)
	local mask = sprite(root .. "pumpjack-horsehead-mask", 206, 202, -4, -24)
	mask.tint, mask.blend_mode = tint, "additive"
	local shadow = sprite("__base__/graphics/entity/pumpjack/pumpjack-horsehead-shadow", 292, 78, 17.75, 14.5)
	shadow.draw_as_shadow = true
	return { north = { layers = { head, mask, shadow } } }
end

local function water_base(graphics)
	-- Bob's 2.1 adapter moves the four base views into a visualisation. Do not
	-- overwrite a light or a third-party patch inserted before the base.
	for _, visual in ipairs(graphics.working_visualisations or {}) do
		if visual.always_draw then
			for _, direction in ipairs({ "north", "east", "south", "west" }) do
				local animation = visual[direction .. "_animation"]
				for _, layer in ipairs(animation and animation.layers or {}) do
					if layer.filename == "__bobmining__/graphics/entity/water-miner/water-miner-base.png" then
						layer.filename = root .. "water-pumpjack-base.png"
					end
				end
			end
		end
	end
end

family.each(tiers, 0.5, 2, function(entity, map, tier, tint, speed)
	local name = entity.name
	lib.setup_standard_entity(name, tier, {
		type = "mining-drill", icon_name = "pumpjack", base_entity_name = "pumpjack", mod = "bobs", group = "mining",
		particles = { small = 3 }, tint = tint, icon_base = map.water and "water-pumpjack" or "pumpjack",
	})
	if map.water then
		lib.create_particle(name, "pumpjack", lib.particle_index.big, 1, util.color("#3083bf"))
		lib.create_particle(name, "pumpjack", lib.particle_index.medium, 2, util.color("#3083bf"))
	end
	remnants(name, map.water, tint)
	-- Flipped oil pumps retain their dedicated base and outlet geometry.
	for _, graphics in pairs({ entity.graphics_set, entity.graphics_set_flipped }) do
		if map.water then water_base(graphics) end
		graphics.animation = horsehead(map.water, tint, speed)
	end
end)
