-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library
--
-- See LICENSE.md in the project directory for license information.

if ... ~= "__reskins-library__.api.sprites.belts" then
	return require("__reskins-library__.api.sprites.belts")
end

local util = require("util")
local styles = require("__reskins-library__.api.defines").belt_sprites
local sheets = {
	[styles.standard] = { file = "transport-belt-1", frames = 16 },
	[styles.express] = { file = "transport-belt-2", frames = 32 },
}
local path = "__reskins-library__/graphics/entity/base/transport-belt/"

local function layer(sheet, suffix)
	return {
		filename = path .. sheet.file .. suffix,
		priority = "extra-high", width = 128, height = 128, scale = 0.5,
		frame_count = sheet.frames, direction_count = 20,
	}
end

---@class Reskins.Lib.Sprites.Belts
local belts = {}

---@param belt_sprites Reskins.Lib.Defines.BeltSprites
---@param tint data.Color
---@return data.TransportBeltAnimationSet
function belts.get_belt_animation_set(belt_sprites, tint)
	local sheet = sheets[belt_sprites]
	if not sheet then error("Недопустимый набор спрайтов конвейера: " .. tostring(belt_sprites)) end
	local mask = layer(sheet, "-mask.png")
	mask.blend_mode, mask.tint = "additive", util.copy(tint)
	return { animation_set = { layers = { layer(sheet, "-baked.png"), mask } } }
end

return belts
