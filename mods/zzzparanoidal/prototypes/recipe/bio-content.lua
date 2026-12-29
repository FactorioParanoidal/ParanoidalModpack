local tiers = require("prototypes.bio-tiers")

local function category(spec)
	return {type = "recipe-category", name = spec.category}
end

-- The category pass precedes recipes, with the farm categories first.
data:extend({
	category(tiers.farm[2]), category(tiers.farm[3]),
	category(tiers.greenhouse[2]), category(tiers.greenhouse[3]),
	category(tiers.reactor[2]), category(tiers.reactor[3]),
})

local function item(name, amount)
	return {type = "item", name = name, amount = amount}
end

local function upgrade(spec, ingredients)
	return {
		type = "recipe",
		name = spec.name,
		ingredients = ingredients,
		enabled = false,
		energy_required = 5,
		results = {item(spec.name, 1)},
		subgroup = spec.subgroup,
		order = spec.order,
	}
end

local function garden(name, order, energy, ingredients)
	return {
		type = "recipe",
		name = name,
		localised_name = {"entity-name." .. name},
		enabled = false,
		energy_required = energy,
		ingredients = ingredients,
		results = {item(name, 1)},
		subgroup = "bio-bio-gardens-fluid",
		order = order,
		allow_as_intermediate = true,
		always_show_made_in = false,
		allow_decomposition = true,
	}
end

local icons = "__zzzparanoidal__/graphics/Bio_Industries_graphics/graphics/icons/"
local function clean_air(name, energy, emissions, tint, fertilizer, badge)
	local layers = {
		{icon = icons .. "signal/bi_signal_recycle.png", icon_size = 64, icon_mipmaps = 4},
		{icon = icons .. "signal/bi_signal_pollution_particle.png", icon_size = 64, icon_mipmaps = 4, scale = 0.3},
	}
	local ingredients = {{type = "fluid", name = "water", amount = 50}}
	if fertilizer then
		ingredients[2] = item(fertilizer, 1)
		layers[3] = {icon = icons .. badge, icon_size = 64, icon_mipmaps = 4, scale = 0.25, shift = {-8, 8}}
	end
	return {
		type = "recipe",
		name = name,
		icons = layers,
		categories = {"clean-air"},
		subgroup = "bio-bio-gardens-fluid",
		order = name,
		enabled = false,
		hide_from_player_crafting = true,
		always_show_made_in = true,
		allow_decomposition = false,
		emissions_multiplier = emissions,
		energy_required = energy,
		ingredients = ingredients,
		results = {{type = "item", name = "bi-purified-air", amount = 1, independent_probability = 0}},
		crafting_machine_tint = {
			primary = tint,
			secondary = {r = 0, g = 0, b = 0, a = 0},
			tertiary = {r = 0, g = 0, b = 0, a = 0},
			quaternary = {r = 0, g = 0, b = 0, a = 0},
		},
	}
end

-- Only the original garden has an explicit description; larger versions inherit theirs.
local first_garden = garden("bi-bio-garden", "a[bi]-1", 10, {
	item("concrete", 50), item("angels-stone-crushed", 100), item("seedling", 30),
})
first_garden.localised_description = {"entity-description.bi-bio-garden"}

data:extend({
	upgrade(tiers.greenhouse[2], {
		item("steel-plate", 10), item("concrete", 10), item("deadlock-large-lamp", 5), item("bi-bio-greenhouse", 2),
	}),
	upgrade(tiers.greenhouse[3], {
		item("plastic-bar", 10), item("refined-concrete", 10), item("deadlock-large-lamp", 5), item(tiers.greenhouse[2].name, 2),
	}),
	upgrade(tiers.farm[2], {
		item("bi-bio-farm", 2), item(tiers.greenhouse[2].name, 4), item("concrete", 40),
		item("wood", 50), item("bob-steel-pipe", 30),
	}),
	upgrade(tiers.farm[3], {
		item(tiers.farm[2].name, 2), item(tiers.greenhouse[3].name, 4), item("refined-concrete", 40),
		item("wood", 100), item("bob-brass-pipe", 30),
	}),
	upgrade(tiers.reactor[2], {
		item("bi-bio-reactor", 2), item("bob-aluminium-plate", 20), item("electronic-circuit", 5),
	}),
	upgrade(tiers.reactor[3], {
		item(tiers.reactor[2].name, 2), item("plastic-bar", 20), item("advanced-circuit", 5),
	}),
	first_garden,
	garden("bi-bio-garden-large", "a[bi]-2", 25, {
		item("bi-bio-garden", 10), item("seedling", 100), item("angels-reinforced-concrete-brick", 100),
	}),
	garden("bi-bio-garden-huge", "a[bi]-3", 60, {
		item("bi-bio-garden-large", 10), item("iron-plate", 50),
		item("angels-titanium-concrete-brick", 500), item("seedling", 200),
	}),
	clean_air("bi-purified-air-1", 40, 0.5, {r = 0.43, g = 0.73, b = 0.37, a = 0.60}, "fertilizer", "fertilizer.png"),
	clean_air("bi-purified-air-2", 100, 1.0, {r = 0.73, g = 0.37, b = 0.52, a = 0.60}, "bi-adv-fertilizer", "fertilizer_advanced.png"),
	clean_air("bi-purified-air-0", 10, 0.25, {r = 255, g = 255, b = 255, a = 0.60}),
})
