-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library
--
-- See LICENSE.md in the project directory for license information.

if ... ~= "__reskins-library__.api.icons.pipes" then return require("__reskins-library__.api.icons.pipes") end

local material_path = require("__reskins-library__.api.pipe-material")
---@class Reskins.Lib.Icons.Pipes
local pipes = {}

---@param prototype data.PipePrototype|data.PipeToGroundPrototype
---@param material_type PipeMaterialType
---@param tier? integer
---@return DeferrableIconData|DeferrableIconDatum
function pipes.get_icon(prototype, material_type, tier)
	assert(prototype, "Недопустимый параметр: 'prototype' не должен быть nil.")
	local kind = prototype.type
	assert(kind == "pipe" or kind == "pipe-to-ground", "Поддерживаются только трубы и подземные трубы.")
	local layer = {
		icon = material_path("icons", kind, material_type) .. "-" .. kind .. "-icon.png",
		icon_size = 64, scale = 0.5,
	}
	-- Load on use: tiers itself depends on the icons API.
	local tiers = require("__reskins-library__.api.tiers")
	if not (tiers.is_pipe_tier_labeling_enabled and tiers.is_tier_labeling_enabled) then
		return { name = prototype.name, type_name = kind, icon_datum = layer }
	end
	return {
		name = prototype.name, type_name = kind,
		icon_data = tiers.append_tier_labels(tier or 0, { layer }),
		pictures = require("__reskins-library__.api.sprites").create_sprite_from_icon(layer),
	}
end

return pipes
