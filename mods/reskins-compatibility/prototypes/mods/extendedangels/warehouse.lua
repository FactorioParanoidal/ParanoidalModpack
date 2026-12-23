-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Compatibility. See LICENSE.md for license information.

if not (mods["extendedangels"] and reskins.angels and reskins.angels.triggers.storage.entities) then return end
local storage = require("__reskins-angels__.prototypes.functions.storage")
local lib = reskins.lib
local tinting = lib.settings.get_value("reskins-compatibility-extendedangels-warehouse-tiering")
local offset = lib.settings.get_value("reskins-lib-tier-mapping") == "progression-map" and 1 or 0
local overlay = "__reskins-compatibility__/graphics/entity/extendedangels/warehouse/warehouse-"
local icons = "__reskins-angels__/graphics/icons/addons-storage/warehouse/"

local function apply(mode, level)
	local kind = mode and "logistic-container" or "container"
	local name = "angels-warehouse" .. (mode and "-" .. mode or "") .. (level > 1 and "-mk" .. level or "")
	local entity = data.raw[kind][name]
	if not entity then return end
	local tier = level + offset
	local tint = lib.tiers.get_tint(tier)
	local inputs = {
		type = kind, mod = "compatibility", group = "extendedangels", icon_name = "warehouse",
		icon_filename = icons .. storage.base("warehouse", mode) .. "-icon-base.png",
		icon_layers = tinting and 3 or 1, tint = tint, make_explosions = false, make_remnants = false,
		base_entity_name = "oil-refinery", particles = { ["big-tint"] = 5, medium = 2 },
	}
	if level == 1 then
		-- Angel's has already assigned its explosion and container picture.
		lib.set_inputs_defaults(inputs)
		lib.construct_icon(name, tier, inputs)
	else
		lib.setup_standard_entity(name, tier, inputs)
		lib.create_explosions_and_particles(name, {
			base_entity_name = inputs.base_entity_name, type = kind, tint = storage.tint(mode), particles = inputs.particles,
		})
		entity.picture = storage.picture("warehouse", mode)
	end
	if not tinting then return end
	if not (entity.picture and entity.picture.layers) then return end
	-- The first tier may still be sharing Angel's original picture with a
	-- derivative. Only this building should acquire the level overlay.
	if level == 1 then entity.picture = table.deepcopy(entity.picture) end
	local layers = entity.picture.layers
	local mask = storage.sprite(overlay .. "mask", 391, 446, -0.5, -15)
	mask.tint, mask.blend_mode = tint, "additive"
	layers[#layers + 1] = storage.sprite(overlay .. "overlay-baked", 391, 446, -0.5, -15)
	layers[#layers + 1] = mask
end

for level = 1, 4 do
	apply(nil, level)
	for _, mode in ipairs(storage.modes) do apply(mode, level) end
end
