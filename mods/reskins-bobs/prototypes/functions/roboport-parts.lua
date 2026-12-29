-- Copyright (c) 2024 Kirazy. See LICENSE.
-- Personal and vehicle parts intentionally use the same vehicle artwork.
-- The first equipment tier has no suffix, but the first numbered base does.
local categories = { "robot", "chargepad", "antenna" }
local tiers = {
	{ suffix = "", tier = 1, prog_tier = 2 },
	{ suffix = "-2", tier = 2, prog_tier = 3 },
	{ suffix = "-3", tier = 3, prog_tier = 4 },
	{ suffix = "-4", tier = 4, prog_tier = 5 },
}

local function part(filename)
	return { filename = filename, size = 64, priority = "medium", flags = { "no-crop" }, scale = 0.5 }
end

return function(prefix, equipment_category)
	-- Omit type: construct the item icon, not an icon on the equipment.
	local inputs = { equipment_category = equipment_category, mod = "bobs", group = "vehicle-equipment" }
	reskins.lib.set_inputs_defaults(inputs)
	for _, category in pairs(categories) do
		local stem = "vehicle-part-" .. category
		local path = "__reskins-bobs__/graphics/equipment/vehicle-equipment/" .. stem .. "/"
		local mask_file = path .. stem .. "-equipment-mask.png"
		local name_prefix = prefix .. category .. "-equipment"
		for index, map in pairs(tiers) do
			local name = name_prefix .. map.suffix
			local equipment = data.raw["roboport-equipment"][name]
			if equipment then
				local tier = reskins.lib.tiers.get_tier(map)
				local base = category ~= "robot" and stem .. "-" .. index or nil
				inputs.icon_name, inputs.icon_base = stem, base
				inputs.tint = reskins.lib.tiers.get_tint(tier)
				reskins.lib.construct_icon(name, tier, inputs)
				local mask = part(mask_file)
				mask.blend_mode, mask.tint = "additive", inputs.tint
				equipment.sprite = { layers = { part(path .. (base or stem) .. "-equipment-base-baked.png"), mask } }
			end
		end
	end
end
