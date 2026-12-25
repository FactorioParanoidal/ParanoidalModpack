-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Compatibility. See LICENSE.md for license information.

if not (mods["angels-smelting-extended"] and reskins.angels) then return end
local items, recipes = data.raw.item, data.raw.recipe
local dies = { ["ASE-sand-die"] = "expendable-mold", ["ASE-metal-die"] = "non-expendable-mold" }
for name, image in pairs(dies) do
	local item = items[name]
	if item and mods["angelssmeltinggraphics"] then
		item.icon, item.icon_size = nil, nil
		item.icons = { { icon = "__angelssmeltinggraphics__/graphics/icons/" .. image .. ".png", icon_size = 32, scale = 1 } }
	end
end

local composites = {}
local scale = reskins.angels.constants.recipe_corner_scale
local function composite(name, product, first, second)
	if not recipes[name] or not items[product] then return end
	local layers = { { name = product, type_name = "item" } }
	for i, source in ipairs({ first, second }) do
		local kind = source:find("^angels%-liquid%-") and "fluid" or "item"
		if not data.raw[kind][source] then return end
		layers[i + 1] = { name = source, type_name = kind, scale = scale, shift = { i == 1 and -10 or 10, -10 } }
	end
	composites[name] = layers
end

local powder = items["angels-casting-powder-tungsten"] and "angels-casting-powder-tungsten" or "casting-powder-tungsten"
composite("angels-plate-tungsten", "bob-tungsten-plate", powder)
composite("angels-plate-tungsten-2", "bob-tungsten-plate", "angels-roll-tungsten")
for _, metal in ipairs({ "invar", "nitinol", "brass", "bronze", "gunmetal" }) do
	composite("angels-plate-" .. metal .. "-2", "bob-" .. metal .. "-alloy", "angels-roll-" .. metal)
end
composite("angels-plate-cobalt-steel-1", "bob-cobalt-steel-alloy", "angels-liquid-molten-iron", "angels-liquid-molten-cobalt")
composite("angels-plate-cobalt-steel-2", "bob-cobalt-steel-alloy", "angels-liquid-molten-steel", "angels-liquid-molten-cobalt")
for _, metal in ipairs({ "iron", "titanium", "steel", "tungsten", "nitinol", "cobalt-steel", "brass" }) do
	local gear = metal .. "-gear-wheel"
	if not items[gear] and items["bob-" .. gear] then gear = "bob-" .. gear end
	composite("angels-" .. metal .. "-gear-wheel-casting", gear, metal == "tungsten" and powder or "angels-liquid-molten-" .. metal)
	composite("ASE-" .. metal .. "-gear-casting-expendable", gear, "ASE-sand-die")
	composite("ASE-" .. metal .. "-gear-casting-advanced", gear, "ASE-metal-die")
end
reskins.lib.icons.create_and_assign_combined_icons_from_sources_to_recipe(composites)

local brass = recipes["angels-brass-smelting-4"]
if brass and data.raw["item-subgroup"]["angels-brass-casting"] then
	brass.order, brass.subgroup = "d", "angels-brass-casting"
end
