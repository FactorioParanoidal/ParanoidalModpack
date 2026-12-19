-- Copyright (c) 2024 Kirazy. Part of Artisanal Reskins: Compatibility. See LICENSE.md.
if not (mods["classic-mining-drill"] and reskins.bobs and reskins.bobs.triggers.mining.entities) then return end
local family = require("__reskins-bobs__.prototypes.functions.mining-family")
local root = "__reskins-compatibility__/graphics/entity/classic-mining-drill/electric-mining-drill/"
local original = "__classic-mining-drill__/graphics/entity/mining-drill/electric-mining-drill-"
local frames = {
	north = { "N", { 196, 226, 0, -8 }, { 201, 223, 1.25, -7.25 } },
	east = { "E", { 211, 197, 3.75, -1.25 }, { 221, 195, 6.25, -0.25 } },
	south = { "S", { 196, 219, 0, -1.25 }, { 200, 206, 1, 2.5 } },
	west = { "W", { 211, 197, -3.75, -0.75 }, { 229, 195, 1.25, -0.25 } },
}

local function graphics(area, tint, speed)
	local animation = {}
	for direction, rect in pairs(frames) do
		local letter = rect[1]
		local function sheet(stem, geometry)
			local sprite = family.layer(stem, geometry or rect[2], speed)
			sprite.frame_count, sprite.line_length, sprite.run_mode = 64, 8, "forward-then-backward"
			return sprite
		end
		local prefix = root .. "mining-drill-" .. letter
		local mask, light = sheet(prefix .. "-mask"), sheet(prefix .. "-highlights")
		mask.tint, light.blend_mode = tint, reskins.lib.settings.blend_mode
		local shadow = sheet(original .. letter .. "-drill-shadow", rect[3])
		shadow.flags, shadow.draw_as_shadow = { "shadow" }, true
		local layers = { sheet(original .. letter), mask, light, shadow }
		if area then table.insert(layers, 2, sheet(root .. "area-end/area-drill-" .. letter)) end
		animation[direction] = { layers = layers }
	end
	return { animation = animation }
end

family.drills("classic-mining-drill", function(entity, area, tint, speed)
	entity.graphics_set = graphics(area, tint, speed)
	entity.wet_mining_graphics_set = graphics(area, tint, speed)
	entity.integration_patch = util.empty_sprite()
end)
