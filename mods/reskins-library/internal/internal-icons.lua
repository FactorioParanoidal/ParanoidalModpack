-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library
--
-- See LICENSE.md in the project directory for license information.

reskins.internal = reskins.internal or {}
local internal, lib = reskins.internal, reskins.lib
internal.deferrable_icons = internal.deferrable_icons or {}

function internal.store_icon_for_deferred_assigment_in_stage(stage, entry)
	lib.icons.store_icon_for_deferred_assigment_in_stage(internal.deferrable_icons, stage, entry)
end

function internal.assign_icons_deferred_to_stage(stage)
	lib.icons.consume_stage(internal.deferrable_icons, stage)
end

---@class AssignOrderInputs
---@field type? string
---@field sort_order? data.Order
---@field sort_group? string
---@field sort_subgroup? string

---@class CreateIconsFromListInputs : ConstructIconInputsOld, ConstructTechnologyIconInputsOld
---@field flat_icon? boolean
---@field image? string
---@class CreateIconsFromListOverrides : CreateIconsFromListInputs
---@field tier? integer
---@field prog_tier? integer
---@field uses_belt_mask? boolean
---@alias CreateIconsFromListTable table<string, CreateIconsFromListOverrides>

-- Constructors treat inputs as read-only. Merge only the top level, preserving
-- explicit false overrides (in particular make_icon_pictures and tier_labels).
local function parameters(defaults, overrides, kind)
	local result = {}
	for k, value in pairs(defaults) do result[k] = value end
	for k, value in pairs(overrides) do result[k] = value end
	result.type = kind
	assert(result.mod, "Для создания значка необходимо указать мод.")
	assert(result.group, "Для создания значка необходимо указать группу.")
	return result
end

local function flat_filename(inputs, name, technology)
	local folder = inputs.group
	if inputs.subgroup then folder = folder .. "/" .. inputs.subgroup end
	local root = technology and "/graphics/technology/" or "/graphics/icons/"
	return reskins[inputs.mod].directory .. root .. folder .. "/" .. (inputs.image or name) .. ".png"
end

---@param entries CreateIconsFromListTable
---@param defaults CreateIconsFromListInputs
function internal.create_icons_from_list(entries, defaults)
	for name, overrides in pairs(entries) do
		local kind = overrides.type or defaults.type or "item"
		local group = data.raw[kind]
		if group and group[name] then
			local inputs = parameters(defaults, overrides, kind)
			local technology = kind == "technology"
			local tier = 0
			if inputs.flat_icon then
				local field = technology and "technology_icon_filename" or "icon_filename"
				inputs[field] = inputs[field] or flat_filename(inputs, name, technology)
			else
				tier = lib.tiers.get_tier(inputs.tier or 0, inputs.prog_tier)
				if inputs.uses_belt_mask then
					inputs.tint = lib.tiers.get_belt_tint(tier)
				elseif not inputs.tint and not inputs.untinted_icon_mask then
					inputs.tint = lib.tiers.get_tint(tier)
				end
			end
			if technology then
				lib.construct_technology_icon(name, inputs)
			else
				lib.construct_icon(name, tier, inputs)
			end
		end
	end
end
