-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library
--
-- See LICENSE.md in the project directory for license information.

local resolve_highlight = require("prototypes.functions.highlight-bake-v5")
local lib = reskins.lib
local util = require("util")

---@class ConstructIconInputsOld
---@field type? string
---@field mod? string
---@field group? string
---@field subgroup? string
---@field untinted_icon_mask? boolean
---@field tint? data.Color
---@field icon_name? string
---@field icon_base? string
---@field icon_mask? string
---@field icon_mask_filename? data.FileName
---@field icon_highlights? string
---@field tier_labels? boolean
---@field icon_filename? data.FileName
---@field icon_size? data.SpriteSizeType
---@field icon_layers? 1|2|3
---@field icon_extras? data.IconData[]
---@field make_icon_pictures? boolean False preserves the original item-on-ground sprite.
---@field icon_picture_extras? data.Sprite[]
---@field equipment_category? EquipmentCategory
---@field defer_to_data_updates? boolean
---@field defer_to_data_final_fixes? boolean
---@class ConstructTechnologyIconInputsOld : ConstructIconInputsOld
---@field technology_icon_filename? data.FileName
---@field technology_icon_size? data.SpriteSizeType
---@field technology_icon_layers? 1|2|3
---@field technology_icon_extras? data.IconData[]

local function append(target, extras)
	if not extras then return end
	for _, layer in ipairs(extras) do target[#target + 1] = layer end
end

-- Only new, locally owned layers are submitted to the bake lookup. Extra
-- GUI layers and ground sprites are attached afterwards and never baked.
local function build(inputs, technology)
	local file, size, count, folder, marker
	if technology then
		file, size = inputs.technology_icon_filename, inputs.technology_icon_size or 128
		count, folder, marker = inputs.technology_icon_layers, "technology", "-technology-"
	else
		file, size = inputs.icon_filename, inputs.icon_size or 64
		count, folder, marker = inputs.icon_layers, "icons", "-icon-"
	end
	count = count or (file and 1 or 3)
	local path
	if not file or count > 1 then
		local group = inputs.group
		if inputs.subgroup then group = group .. "/" .. inputs.subgroup end
		path = reskins[inputs.mod].directory .. "/graphics/" .. folder .. "/" .. group .. "/" .. inputs.icon_name .. "/"
	end
	local name = inputs.icon_name
	local base = file or path .. (inputs.icon_base or name) .. marker .. "base.png"
	local layers = { { icon = base, icon_size = size } }
	if count >= 2 then
		layers[2] = {
			icon = inputs.icon_mask_filename or path .. (inputs.icon_mask or name) .. marker .. "mask.png", icon_size = size,
			tint = not inputs.untinted_icon_mask and inputs.tint or nil,
		}
	end
	if count >= 3 then
		local light = resolve_highlight(layers[1], layers[2], path .. (inputs.icon_highlights or name) .. marker .. "highlights.png")
		if light then layers[3] = { icon = light, icon_size = size, tint = { 1, 1, 1, 0 } } end
	end
	return layers
end

local function assign(inputs, entry)
	local stages = lib.defines.stage
	local stage = inputs.defer_to_data_final_fixes and stages.data_final_fixes or inputs.defer_to_data_updates and stages.data_updates
	if stage then
		reskins.internal.store_icon_for_deferred_assigment_in_stage(stage, entry)
	else
		lib.icons.assign_deferrable_icon(entry)
	end
end

---@param name string
---@param inputs ConstructTechnologyIconInputsOld
function lib.construct_technology_icon(name, inputs)
	local layers = build(inputs, true)
	append(layers, inputs.technology_icon_extras)
	assign(inputs, { name = name, type_name = "technology", icon_data = layers })
end

local function ground_sprite(inputs, layers)
	if inputs.make_icon_pictures == false or inputs.type == "recipe" or inputs.type == "fluid" then return nil end
	local sprite = lib.sprites.create_sprite_from_icons(layers)
	if inputs.icon_picture_extras and inputs.icon_picture_extras[1] then
		if not sprite.layers then sprite = { layers = { sprite } } end
		append(sprite.layers, inputs.icon_picture_extras)
	end
	return sprite
end

---@param name string
---@param tier integer
---@param inputs ConstructIconInputsOld
function lib.construct_icon(name, tier, inputs)
	local layers = build(inputs, false)
	local pictures = ground_sprite(inputs, layers)
	append(layers, inputs.icon_extras)
	if inputs.equipment_category then table.insert(layers, 1, lib.icons.get_equipment_icon_background(inputs.equipment_category)) end
	if inputs.tier_labels ~= false and tier and tier > 0 and lib.tiers.is_tier_labeling_enabled then
		lib.tiers.append_tier_labels(tier, layers)
	end
	assign(inputs, { name = name, type_name = inputs.type or "item", icon_data = layers, pictures = pictures })
end

---@class TechnologyEquipmentOverlayParameters
---@field is_vehicle? boolean
---@field scale? number
---@param parameters? TechnologyEquipmentOverlayParameters
---@return data.IconData
function lib.technology_equipment_overlay(parameters)
	local equipment = parameters and parameters.is_vehicle and "vehicle" or "personal"
	local scale = parameters and parameters.scale or 0.5
	return {
		icon = "__reskins-library__/graphics/technology/" .. equipment .. "-equipment-overlay.png",
		icon_size = 128, shift = { 64 * scale, 100 * scale }, scale = scale,
	}
end

---@alias TechnologyConstant "battery"|"braking-force"|"capacity"|"count"|"damage"|"follower-count"|"ghost"|"health"|"logistic-slot"|"map-zoom"|"mining"|"mining-productivity"|"movement-speed"|"range"|"speed"
---@param constant TechnologyConstant
---@param scale? number
---@return data.IconData
function lib.return_technology_effect_icon(constant, scale)
	local stem = constant == "ghost" and "time-to-live-ghosts" or constant
	return {
		icon = "__core__/graphics/icons/technology/constants/constant-" .. stem .. ".png",
		icon_size = 128, shift = util.mul_shift({ 100, 100 }, scale or 1), scale = scale,
	}
end
