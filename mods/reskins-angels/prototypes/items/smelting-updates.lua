-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods
--
-- See LICENSE.md in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not (reskins.angels and reskins.angels.triggers.smelting.items) then
	return
end

---@type CreateIconsFromListInputs
local inputs = {
	mod = "angels",
	group = "smelting",
	make_icon_pictures = false,
	flat_icon = true,
}

local smelting = require("__reskins-angels__/prototypes/functions/smelting-icons")
if not mods["angelssmelting"] then
	smelting.crushed_plates()
	return
end

---@type CreateIconsFromListTable
local intermediates = {
	-- Vanilla Plates
	["copper-plate"] = { icon_filename = "__base__/graphics/icons/copper-plate.png", icon_size = 64 },
	["iron-plate"] = { subgroup = "plates", image = "angels-plate-iron" },
	["steel-plate"] = { icon_filename = "__base__/graphics/icons/steel-plate.png", icon_size = 64 },

	-- Pure Angels Plates
	["angels-plate-aluminium"] = { subgroup = "plates" },
	["angels-plate-chrome"] = { subgroup = "plates" },
	["angels-plate-cobalt"] = { subgroup = "plates" },
	["angels-plate-glass"] = { mod = "lib", group = "shared", subgroup = "items", image = "glass" },
	["angels-plate-gold"] = { mod = "lib", group = "shared", subgroup = "items", image = "gold-plate" },
	["angels-plate-hot-iron"] = { subgroup = "plates" },
	["angels-plate-iron"] = { subgroup = "plates" },
	["angels-plate-lead"] = { subgroup = "plates" },
	["angels-plate-manganese"] = { subgroup = "plates" },
	["angels-plate-nickel"] = { subgroup = "plates" },
	["angels-plate-platinum"] = { subgroup = "plates" },
	["angels-plate-silver"] = { subgroup = "plates" },
	["angels-plate-steel"] = { icon_filename = "__base__/graphics/icons/steel-plate.png", icon_size = 64 },
	["angels-plate-tin"] = { subgroup = "plates" },
	["angels-plate-titanium"] = { subgroup = "plates" },
	["angels-plate-tungsten"] = { subgroup = "plates" },
	["angels-plate-zinc"] = { subgroup = "plates" },

	-- Bob's Plates
	["bob-aluminium-plate"] = { subgroup = "plates", image = "angels-plate-aluminium" },
	["bob-bronze-alloy"] = { subgroup = "plates" },
	["bob-brass-alloy"] = { subgroup = "plates" },
	["bob-cobalt-plate"] = { subgroup = "plates", image = "angels-plate-cobalt" },
	["bob-cobalt-steel-alloy"] = { subgroup = "plates" },
	["bob-glass"] = { mod = "lib", group = "shared", subgroup = "items", image = "glass" },
	["bob-gold-plate"] = { mod = "lib", group = "shared", subgroup = "items", image = "gold-plate" },
	["bob-gunmetal-alloy"] = { subgroup = "plates" },
	["bob-invar-alloy"] = { subgroup = "plates" },
	["bob-lead-plate"] = { subgroup = "plates", image = "angels-plate-lead" },
	["bob-nickel-plate"] = { subgroup = "plates", image = "angels-plate-nickel" },
	["bob-nitinol-alloy"] = { subgroup = "plates" },
	["bob-silver-plate"] = { subgroup = "plates", image = "angels-plate-silver" },
	["bob-tin-plate"] = { subgroup = "plates", image = "angels-plate-tin" },
	["bob-titanium-plate"] = { subgroup = "plates", image = "angels-plate-titanium" },
	["bob-zinc-plate"] = { subgroup = "plates", image = "angels-plate-zinc" },

	-- Pure Angels Wires
	["angels-wire-gold"] = { mod = "lib", group = "shared", subgroup = "items", image = "gilded-copper-cable" },
	["angels-wire-platinum"] = { subgroup = "intermediates" },
	["angels-wire-silver"] = { subgroup = "intermediates" },
	["angels-wire-tin"] = { subgroup = "intermediates" },

	-- Wires
	["copper-cable"] = { icon_filename = "__base__/graphics/icons/copper-cable.png", icon_size = 64 },
	["bob-gilded-copper-cable"] = { mod = "lib", group = "shared", subgroup = "items", image = "gilded-copper-cable" },
	["bob-tinned-copper-cable"] = { subgroup = "intermediates", image = "angels-wire-tin" },

	-- Miscellaneous
	["bob-solder"] = { mod = "lib", group = "shared", subgroup = "items", image = "solder" },
	["angels-solder"] = { mod = "lib", group = "shared", subgroup = "items", image = "solder" },
	["angels-silicon-wafer"] = { mod = "lib", group = "shared", subgroup = "items", image = "silicon-wafer" },
	["angels-solid-lime"] = { subgroup = "intermediates", image = "solid-lime" },
	["angels-quartz-crucible"] = { subgroup = "intermediates" },

	-- Sheet Coils from Angel's Extended Smelting and Compression
	["angels-roll-bronze"] = { subgroup = "rolls" },
	["angels-roll-invar"] = { subgroup = "rolls" },
	["angels-roll-nitinol"] = { subgroup = "rolls" },
	["angels-roll-cobalt-steel"] = { subgroup = "rolls" },
	["angels-roll-brass"] = { subgroup = "rolls" },
	["angels-roll-gunmetal"] = { subgroup = "rolls" },

	-- Rods
	["iron-stick"] = {
		icon_filename = "__base__/graphics/icons/iron-stick.png",
		icon_size = 64, -- Put the icon back
	},
	-- ["angels-rod-steel"]
}

local is_boblibrary_same_or_newer_than_2_1_0 = reskins.lib.version.is_same_or_newer(mods["boblibrary"], "2.1.0")
if is_boblibrary_same_or_newer_than_2_1_0 then
	intermediates["tungsten-plate"] = { subgroup = "plates", image = "angels-plate-tungsten" }
else
	intermediates["bob-tungsten-plate"] = { subgroup = "plates", image = "angels-plate-tungsten" }
end

if mods["reskins-bobs"] then
	if is_boblibrary_same_or_newer_than_2_1_0 then
		intermediates["tungsten-carbide"] = { type = "recipe", mod = "bobs", group = "plates", subgroup = "plates", image = "bob-tungsten-carbide" }
	else
		for tier, name in ipairs({ "bob-tungsten-carbide", "bob-tungsten-carbide-2" }) do
			if data.raw.recipe[name] then
				intermediates[name] = {
					type = "recipe", mod = "bobs", group = "plates", subgroup = "plates",
					image = "bob-tungsten-carbide", icon_extras = reskins.angels.num_tier(tier, inputs.group),
				}
			end
		end
	end
end

-- Check if we're using Angel's material colors
if reskins.lib.settings.get_value("reskins-angels-use-angels-material-colors") then
	-- Gears
	if not is_boblibrary_same_or_newer_than_2_1_0 then
		intermediates["bob-cobalt-steel-gear-wheel"] = { subgroup = "gears" }
	end
	intermediates["bob-nitinol-gear-wheel"] = { subgroup = "gears" }
	intermediates["bob-titanium-gear-wheel"] = { subgroup = "gears" }
	intermediates["bob-tungsten-gear-wheel"] = { subgroup = "gears" }

	-- Bearing Balls
	if is_boblibrary_same_or_newer_than_2_1_0 then
		intermediates["bob-brass-bearing-ball"] = { subgroup = "bearing-balls" }
	else
		intermediates["bob-ceramic-bearing-ball"] = { subgroup = "bearing-balls" }
		intermediates["bob-cobalt-steel-bearing-ball"] = { subgroup = "bearing-balls" }
	end
	intermediates["bob-nitinol-bearing-ball"] = { subgroup = "bearing-balls" }
	intermediates["bob-titanium-bearing-ball"] = { subgroup = "bearing-balls" }

	-- Bearings
	if is_boblibrary_same_or_newer_than_2_1_0 then
		intermediates["bob-brass-bearing"] = { subgroup = "bearings" }
	else
		intermediates["bob-ceramic-bearing"] = { subgroup = "bearings" }
		intermediates["bob-cobalt-steel-bearing"] = { subgroup = "bearings" }
	end
	intermediates["bob-nitinol-bearing"] = { subgroup = "bearings" }
	intermediates["bob-titanium-bearing"] = { subgroup = "bearings" }

	-- Bob Warfare Armor
	intermediates["bob-power-armor-mk4"] = { type = "armor", subgroup = "armor" }
	intermediates["bob-power-armor-mk5"] = { type = "armor", subgroup = "armor" }
end

reskins.internal.create_icons_from_list(intermediates, inputs)

-- Number the recipe, not its identically named product. Resolve the glass
-- offset before constructing badges; absent optional rolls need no layers.
local numbered = {}
local function glass(name, tier)
	if not data.raw.recipe[name] then return end
	numbered[name] = {
		type = "recipe", mod = "lib", group = "shared", subgroup = "items", image = "glass",
		icon_extras = reskins.angels.num_tier(tier, inputs.group),
	}
end
local offset = data.raw.recipe["bob-glass"] and 1 or 0
glass("angels-plate-glass", 1 + offset)
glass("angels-plate-glass-2", 2 + offset)
glass("angels-plate-glass-3", 3 + offset)

local function roll(name, image, tier)
	if not data.raw.recipe[name] then return end
	numbered[name] = {
		type = "recipe", subgroup = "rolls", image = image,
		icon_extras = reskins.angels.num_tier(tier, inputs.group),
	}
end
for _, material in ipairs({ "brass", "bronze", "cobalt-steel", "gunmetal", "invar", "nitinol", "tungsten" }) do
	local image = "angels-roll-" .. material
	roll(image .. "-casting", image, 1)
	roll(image .. "-casting-fast", image, 2)
end
if offset == 1 then glass("bob-glass", 1) end
reskins.internal.create_icons_from_list(numbered, inputs)
smelting.composites()

local metals = require("__reskins-library__.internal.metal-pictures")
if reskins.lib.settings.get_value("reskins-angels-use-item-variations") then
	metals.angels_ingots("ingot-")
	-- The pack supplies its curated replacements after the atlas pass.
	if not mods["zzzparanoidal"] then metals.angels_ingots("angels-ingot-") end
end

-- Make variations for powders
local powder_variations = {
	["angels-powder-aluminium"] = "aluminium",
	["angels-casting-powder-tungsten"] = "tungsten-mixture",
	["angels-powder-chrome"] = "chrome",
	["angels-powder-cobalt"] = "cobalt",
	["angels-powder-copper"] = "copper",
	["angels-powder-gold"] = "gold",
	["angels-powder-iron"] = "iron",
	["angels-powder-steel"] = "steel",
	["angels-powder-lead"] = "lead",
	["angels-powder-manganese"] = "manganese",
	["angels-powder-nickel"] = "nickel",
	["angels-powder-platinum"] = "platinum",
	["bob-silicon-powder"] = "silicon",
	["angels-powder-silicon"] = "silicon",
	["angels-powder-silver"] = "silver",
	["angels-powder-tin"] = "tin",
	["angels-powder-titanium"] = "titanium",
	["bob-powdered-tungsten"] = "tungsten",
	["angels-powder-zinc"] = "zinc",
}

for powder, material in pairs(powder_variations) do
	if not data.raw.item[powder] then goto continue end
	local stem = "__reskins-angels__/graphics/icons/smelting/powders/" .. material .. "/powder-" .. material

	-- Ensure that the item icon uses the same as the variations.
	---@type DeferrableIconData
	local deferrable_icon = {
		icon_data = { {
			icon = stem .. ".png",
			icon_size = 64,
			scale = 0.5,
		} },
		pictures = metals.pictures(stem),
		name = powder,
		type_name = "item",
	}

	reskins.lib.icons.assign_deferrable_icon(deferrable_icon)
	::continue::
end

-- Clear recipe icons only if the recipe can inherit its product's art.
local recipes = {
	"aluminium-processed-processing",
	"zinc-processed-processing",
	"bauxite-ore-processing",
	"zinc-ore-processing",
}

for _, name in pairs(recipes) do
	local recipe = data.raw.recipe[name]
	local product = reskins.lib.icons.recipe_icon_product(recipe)
	if product and (product.icon or (product.icons and product.icons[1])) then
		reskins.lib.icons.clear_icon_from_prototype_by_reference(recipe)
	end
end
