-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods
--
-- See LICENSE.md in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not (reskins.angels and reskins.angels.triggers.smelting.items) then
	return
end

---@class OreSpriteVariationsParameters
---@field key "angels"|"lib"
---@field subfolder string # e.g. "smelting/ores"; a folder under reskins[key].directory .. "/graphics/icons"
---@field num_variations? integer # Default 4.
---@field is_light? boolean # Default `nil`.

---Dictionary of ore names and their sprite variation parameters.
---Ore names are shared with the name of the icon subfolder and file.
---@type { [string]: OreSpriteVariationsParameters }
local ores = {
	-- ["angels-ore2"]   = { key = "angels", subfolder = "smelting/ores" }, -- Jivolite
	-- ["angels-ore4"]   = { key = "angels", subfolder = "smelting/ores" }, -- Crotinnium
	-- ["chrome-ore"]    = { key = "angels", subfolder = "smelting/ores" },
	-- ["manganese-ore"] = { key = "angels", subfolder = "smelting/ores" },
	-- ["platinum-ore"]  = { key = "angels", subfolder = "smelting/ores" },
	["bauxite-ore"] = { key = "lib", subfolder = "shared/ores", num_variations = 8 },
	["cobalt-ore"] = { key = "lib", subfolder = "shared/ores" },
	["gold-ore"] = { key = "lib", subfolder = "shared/ores" },
	["lead-ore"] = { key = "angels", subfolder = "smelting/ores" }, -- A cooler black than Bob's
	["nickel-ore"] = { key = "lib", subfolder = "shared/ores" },
	["quartz"] = { key = "lib", subfolder = "shared/ores" },
	["rutile-ore"] = { key = "angels", subfolder = "smelting/ores" }, -- Titanium (dark purple)
	["silver-ore"] = { key = "lib", subfolder = "shared/ores" },
	["thorium-ore"] = { key = "angels", subfolder = "smelting/ores", num_variations = 4, is_light = true }, -- Red
	["tin-ore"] = { key = "angels", subfolder = "smelting/ores", num_variations = 8 }, -- (green)
	["tungsten-ore"] = { key = "lib", subfolder = "shared/ores", num_variations = 8 },
	["zinc-ore"] = { key = "lib", subfolder = "shared/ores" },
}

-- Vanilla-style Angel ores have no alternate sprites yet; leave those ores to their owner.
for ore_name, params in pairs(ores) do
	-- Both ore families use the bob-* directories, including rutile.
	local sprite_name, other = "bob-" .. ore_name, "angels-" .. ore_name
	if not (data.raw.item[sprite_name] or data.raw.item[other]) then goto continue end

	---@type data.IconData[]
	local icon_data = { {
		icon = reskins[params.key].directory .. "/graphics/icons/" .. params.subfolder .. "/" .. sprite_name .. "/" .. sprite_name .. ".png",
		icon_size = 64,
		scale = 0.5,
	} }

	local pictures = reskins.internal.create_sprite_variations(params.key, params.subfolder, sprite_name, params.num_variations or 4, params.is_light)

	for _, name in ipairs({ sprite_name, other }) do
		if data.raw.item[name] then
			reskins.lib.icons.assign_icons_to_prototype_and_related_prototypes(name, "item", icon_data, pictures)
		end
	end
	::continue::
end

-- Setup recipe bases

---Creates the base icon layer for the Ore Sorting Machine ore recipes.
---@return data.IconData
local function make_sorting_icon_base()
	return {
		icon = "__angelsrefininggraphics__/graphics/icons/sort-icon.png",
		icon_size = 32,
	}
end

---Creates the base icon layer for the Crystalizer slag processing recipes.
---@return data.IconData[]
local function make_slag_processing_icon_base()
	return {
		{
			icon = "__angelsrefininggraphics__/graphics/icons/angels-liquid/liquid-recipe-base.png",
			icon_size = 600,
			tint = util.color("#404040b2"),
		},
		{
			icon = "__angelsrefininggraphics__/graphics/icons/angels-liquid/liquid-recipe-top.png",
			icon_size = 600,
			tint = util.color("#ca6311"),
		},
		{
			icon = "__angelsrefininggraphics__/graphics/icons/angels-liquid/liquid-recipe-mid.png",
			icon_size = 600,
			tint = util.color("#613414"),
		},
		{
			icon = "__angelsrefininggraphics__/graphics/icons/angels-liquid/liquid-recipe-bot.png",
			icon_size = 600,
			tint = util.color("#613414"),
		},
	}
end

local shift = { 10, 10 }
local scale = 0.5

-- A map of recipe names to the icon sources used to create a combined icon.
-- The first entry in each IconSources is the first layer of the created icon.
---@type { [string]: IconSources }
local recipe_icon_source_map = {
	-- Ore Sorting Machine Recipes

	-- Lead
	["angels-ore-crushed-mix3-processing"] = {
		{ icon_datum = make_sorting_icon_base() },
		{ name = angelsmods.functions.get_ore_name("angels-lead-ore"), type_name = "item", shift = shift, scale = scale },
	},
	-- Tin
	["angels-ore-crushed-mix4-processing"] = {
		{ icon_datum = make_sorting_icon_base() },
		{ name = angelsmods.functions.get_ore_name("angels-tin-ore"), type_name = "item", shift = shift, scale = scale },
	},
	-- Silicon
	["angels-ore-chunk-mix1-processing"] = {
		{ icon_datum = make_sorting_icon_base() },
		{ name = angelsmods.functions.get_ore_name("angels-quartz"), type_name = "item", shift = shift, scale = scale },
	},
	-- Nickel
	["angels-ore-chunk-mix2-processing"] = {
		{ icon_datum = make_sorting_icon_base() },
		{ name = angelsmods.functions.get_ore_name("angels-nickel-ore"), type_name = "item", shift = shift, scale = scale },
	},
	-- Aluminium
	["angels-ore-chunk-mix3-processing"] = {
		{ icon_datum = make_sorting_icon_base() },
		{ name = angelsmods.functions.get_ore_name("angels-bauxite-ore"), type_name = "item", shift = shift, scale = scale },
	},
	-- Zinc
	["angels-ore-chunk-mix4-processing"] = {
		{ icon_datum = make_sorting_icon_base() },
		{ name = angelsmods.functions.get_ore_name("angels-zinc-ore"), type_name = "item", shift = shift, scale = scale },
	},

	-- -- Fluorite
	-- ["angels-ore-chunk-mix5-processing"]   = {
	--     { icon_datum = make_sorting_icon_base() },
	--     { name = angelsmods.functions.get_ore_name("angels-fluorite-ore"), type_name = "item", shift = shift, scale = scale },
	-- },
	-- -- Manganese?
	-- ["angels-ore-chunk-mix6-processing"]   = {
	--     { icon_datum = make_sorting_icon_base() },
	--     { name = angelsmods.functions.get_ore_name("manganese-ore"), type_name = "item", shift = shift, scale = scale },
	-- },

	-- Titanium
	["angels-ore-crystal-mix1-processing"] = {
		{ icon_datum = make_sorting_icon_base() },
		{ name = angelsmods.functions.get_ore_name("angels-rutile-ore"), type_name = "item", shift = shift, scale = scale },
	},

	-- Gold
	["angels-ore-crystal-mix2-processing"] = {
		{ icon_datum = make_sorting_icon_base() },
		{ name = angelsmods.functions.get_ore_name("angels-gold-ore"), type_name = "item", shift = shift, scale = scale },
	},

	-- Cobalt
	["angels-ore-crystal-mix3-processing"] = {
		{ icon_datum = make_sorting_icon_base() },
		{ name = angelsmods.functions.get_ore_name("angels-cobalt-ore"), type_name = "item", shift = shift, scale = scale },
	},

	-- Silver
	["angels-ore-crystal-mix4-processing"] = {
		{ icon_datum = make_sorting_icon_base() },
		{ name = angelsmods.functions.get_ore_name("angels-silver-ore"), type_name = "item", shift = shift, scale = scale },
	},

	-- Uranium
	["angels-ore-crystal-mix5-processing"] = {
		{ icon_datum = make_sorting_icon_base() },
		{ name = angelsmods.functions.get_ore_name("uranium-ore"), type_name = "item", shift = shift, scale = scale },
	},

	-- Thorium
	["angels-ore-crystal-mix6-processing"] = {
		{ icon_datum = make_sorting_icon_base() },
		{ name = angelsmods.functions.get_ore_name("angels-thorium-ore"), type_name = "item", shift = shift, scale = scale },
	},

	-- Tungsten
	["angels-ore-pure-mix1-processing"] = {
		{ icon_datum = make_sorting_icon_base() },
		{ name = angelsmods.functions.get_ore_name("angels-tungsten-ore"), type_name = "item", shift = shift, scale = scale },
	},

	-- -- Platinum
	-- ["angels-ore-pure-mix2-processing"]    = {
	--     { icon_datum = make_sorting_icon_base() },
	--     { name = angelsmods.functions.get_ore_name("angels-platinum-ore"), type_name = "item", shift = shift, scale = scale },
	-- },

	-- -- Chrome?
	-- ["angels-ore-pure-mix3-processing"]    = {
	--     { icon_datum = make_sorting_icon_base() },
	--     { name = angelsmods.functions.get_ore_name("angels-chrome-ore"), type_name = "item", shift = shift, scale = scale },
	-- },
}

-- Build Crystalizer slag processing recipes
local slag_processing_recipe_names = {
	"angels-slag-processing-2",
	"angels-slag-processing-3",
	"angels-slag-processing-4",
	"angels-slag-processing-5",
	"angels-slag-processing-6",
	"angels-slag-processing-7",
	"angels-slag-processing-8",
	"angels-slag-processing-9",
}

---@type data.Vector[]
local slag_recipe_shifts = {
	{ -11.5, 12 },
	{ 11.5, 12 },
	{ 0, 12 },
}

local function slag_sources(recipe)
	local results = recipe and recipe.results
	if not (results and results[1]) then return end
	local layers, seen = {}, { item = {}, fluid = {} }
	for _, row in ipairs(results) do
		local kind, id = row.type or "item", row.name or row[1]
		if not id or not seen[kind] or id == "angels-void" then return end
		if not seen[kind][id] then
			local shift = slag_recipe_shifts[#layers + 1]
			if not shift then return end -- leave a larger mixture's own icon intact
			layers[#layers + 1] = { name = id, type_name = kind, shift = shift, scale = 0.32 }
			seen[kind][id] = true
		end
	end
	table.insert(layers, 1, { icon_data = make_slag_processing_icon_base() })
	return layers
end

for _, name in ipairs(slag_processing_recipe_names) do
	recipe_icon_source_map[name] = slag_sources(data.raw.recipe[name])
end

reskins.lib.icons.create_and_assign_combined_icons_from_sources_to_recipe(recipe_icon_source_map)
