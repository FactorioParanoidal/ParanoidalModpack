-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods. See LICENSE.md for license information.

local M = {}

-- Do not cache layers or resolved item names across passes. Smelting can
-- change a donor before Refining draws the crushed-ore recipes again.
local function source_map()
	local recipes = data.raw.recipe
	local shift = reskins.angels.constants.recipe_corner_shift
	local scale = reskins.angels.constants.recipe_corner_scale
	local sources = {}
	local function add(recipe, product, badge, kind)
		if not recipes[recipe] then return end
		sources[recipe] = {
			{ name = product, type_name = "item" },
			{ name = badge, type_name = kind or "item", scale = scale, shift = shift },
		}
	end
	return sources, add
end

function M.crushed_plates()
	local first = reskins.lib.prototypes.get_name_of_first_item_that_exists
	local sources, add = source_map()
	add("angels-ore5-crushed-smelting", first("bob-lead-plate", "angels-plate-lead"), "angels-ore5-crushed")
	add("angels-ore6-crushed-smelting", first("bob-tin-plate", "angels-plate-tin"), "angels-ore6-crushed")
	reskins.lib.icons.create_and_assign_combined_icons_from_sources_to_recipe(sources)
end

function M.composites()
	local first = reskins.lib.prototypes.get_name_of_first_item_that_exists
	local sources, add = source_map()
	local function cast(material, item)
		add("angels-plate-" .. material, item, "angels-liquid-molten-" .. material, "fluid")
	end
	local function plate(material, item)
		cast(material, item)
		add("angels-plate-" .. material .. "-2", item, "angels-roll-" .. material)
	end
	local function vanilla(material, ore)
		local item = material .. "-plate"
		local crushed = "angels-ore" .. ore .. "-crushed"
		add(crushed .. "-smelting", item, crushed)
		add(item, item, crushed)
		plate(material, item)
		local stem = "angels-" .. material
		add(stem .. "-pebbles-smelting", item, stem .. "-pebbles")
		add(stem .. "-nugget-smelting", item, stem .. "-nugget")
	end

	-- These are donor priorities, not a rule to add a bob- prefix. Missing
	-- donors stay missing: the library then preserves the recipe's own icon.
	plate("aluminium", first("bob-aluminium-plate", "angels-plate-aluminium"))
	plate("chrome", "angels-plate-chrome")
	plate("cobalt", first("cobalt-plate", "angels-plate-cobalt"))
	vanilla("copper", 3)
	add("quartz-glass", "glass", "quartz")
	local gold = first("bob-gold-plate", "angels-plate-gold")
	plate("gold", gold)

	local nickel = first("bob-nickel-plate", "angels-plate-nickel")
	cast("invar", "bob-invar-alloy")
	if data.raw.recipe["bob-invar-alloy"] then
		add("bob-invar-alloy", "bob-invar-alloy", "iron-plate")
		table.insert(sources["bob-invar-alloy"], 2, {
			name = nickel, type_name = "item", scale = reskins.angels.constants.recipe_corner_scale, shift = { -6, -10 },
		})
	end
	vanilla("iron", 1)

	local lead = first("bob-lead-plate", "angels-plate-lead")
	add("bob-lead-plate", lead, "lead-ore")
	plate("lead", lead)
	add("silver-from-lead", lead, "silver-ore")
	plate("manganese", "angels-plate-manganese")
	plate("nickel", nickel)
	cast("nitinol", "bob-nitinol-alloy")
	plate("platinum", "angels-plate-platinum")
	local silver = first("silver-plate", "angels-plate-silver")
	add("silver-plate", silver, "silver-ore")
	plate("silver", silver)
	add("steel-plate", first("angels-plate-hot-iron", "steel-plate"), "iron-plate")
	add("angels-plate-steel-pre-heating", "steel-plate", "angels-plate-hot-iron")
	plate("steel", "steel-plate")
	local tin = first("tin-plate", "angels-plate-tin")
	add("tin-plate", tin, "tin-ore")
	plate("tin", tin)
	plate("titanium", first("bob-titanium-plate", "angels-plate-titanium"))
	plate("zinc", first("bob-zinc-plate", "angels-plate-zinc"))
	for _, material in ipairs({ "brass", "bronze", "gunmetal", "cobalt-steel" }) do
		cast(material, "bob-" .. material .. "-alloy")
	end

	local function wire(material, item, recipe, ingredient)
		add(recipe, item, ingredient)
		add("angels-wire-" .. material .. "-2", item, "angels-wire-coil-" .. material)
	end
	wire("copper", "copper-cable", "copper-cable", "copper-plate")
	wire("gold", first("gilded-copper-cable", "angels-wire-gold"), "angels-wire-gold", gold)
	wire("silver", "angels-wire-silver", "basic-silvered-copper-wire", silver)
	wire("platinum", "angels-wire-platinum", "basic-platinated-copper-wire", "angels-plate-platinum")
	wire("tin", first("tinned-copper-cable", "angels-wire-tin"), "basic-tinned-copper-wire", tin)
	add("angels-wire-insulated-2", "insulated-cable", "angels-wire-coil-insulated")

	local solder = first("solder", "angels-solder")
	add("angels-solder-mixture-smelting", solder, "angels-solder-mixture")
	add("angels-solder", solder, "angels-liquid-molten-solder", "fluid")
	add("angels-solder-2", solder, "angels-roll-solder")
	add("angels-rod-iron-plate", "iron-stick", "iron-plate")
	add("angels-rod-stack-iron-converting", "iron-stick", "angels-rod-stack-iron")
	add("angels-rod-steel-plate", "angels-rod-steel", "steel-plate")
	reskins.lib.icons.create_and_assign_combined_icons_from_sources_to_recipe(sources)
end

return M
