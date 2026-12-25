-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Bob's Mods
--
-- See LICENSE in the project directory for license information.

if not (reskins.bobs and reskins.bobs.triggers.plates.items) then return end

-- Only supply Bob's powders when Angel's does not own the matching product.
local trigger = type(angelsmods) == "table" and angelsmods.trigger
local products = type(trigger) == "table" and trigger.smelting_products
local intermediates = {}
local function powder(name, metal, product)
	local entries = type(products) == "table" and products[metal]
	if type(entries) == "table" and entries[product] then return end
	intermediates[name] = { subgroup = "powders" }
end

powder("bob-alumina", "aluminium", "ingot")
powder("bob-cobalt-oxide", "cobalt", "ingot")
powder("bob-tungsten-oxide", "tungsten", "powder")
powder("bob-powdered-tungsten", "tungsten", "powder")
powder("bob-lead-oxide", "lead", "ingot")
powder("bob-silver-nitrate", "silver", "ingot")

reskins.internal.create_icons_from_list(intermediates, {
	mod = "bobs",
	group = "plates",
	make_icon_pictures = false,
	flat_icon = true,
})
