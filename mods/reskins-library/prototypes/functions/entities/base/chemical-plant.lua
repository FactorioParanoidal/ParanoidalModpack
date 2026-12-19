-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library
--
-- See LICENSE.md in the project directory for license information.

---Reskins the named assembling machine with vanilla-style chemical plant sprites and color masking, and sets up appropriate corpse, explosion, and particle prototypes
---@param name string # [Prototype name](https://wiki.factorio.com/PrototypeBase#name)
---@param tier integer # 1-6 are supported, 0 to disable
---@param tint? table # [Types/Color](https://wiki.factorio.com/Types/Color)
---@param make_tier_labels? boolean
function reskins.lib.apply_skin.chemical_plant(name, tier, tint, make_tier_labels)
	local entity = data.raw["assembling-machine"][name]
	if not entity then return end
	---@type SetupStandardEntityInputs
	local inputs = {
		type = "assembling-machine",
		icon_name = "chemical-plant",
		base_entity_name = "chemical-plant",
		mod = "lib",
		group = "common",
		particles = { ["big"] = 1, ["medium"] = 2 },
		tier_labels = make_tier_labels,
		tint = tint and tint or reskins.lib.tiers.get_tint(tier),
	}

	reskins.lib.setup_standard_entity(name, tier, inputs)
	local plants = reskins.lib.sprites.chemical_plants
	data.raw.corpse[name .. "-remnants"].animation = plants.get_standard_remnants(inputs.tint)

	-- A derived tier can still share its graphics_set with the source machine.
	local graphics = {}
	for key, value in pairs(entity.graphics_set or {}) do graphics[key] = value end
	graphics.animation = plants.get_standard_animation(inputs.tint)
	graphics.working_visualisations = plants.get_standard_working_visualisations()
	entity.graphics_set = graphics
end
