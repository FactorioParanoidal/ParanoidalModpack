-- Two alternatives using the ordinary seed extractor, farm and processor.
local raw = data.raw
local sorting = raw.recipe["angels-sorting-temperate-3"]
local farming = raw.technology["angels-bio-temperate-farming-1"]
if not sorting or not farming or not raw.item["angels-solid-fruit"] then return end

local function recipe(name, icon, subgroup, order, categories, time, ingredient, amount, product, yield)
	return {
		type = "recipe", name = name, enabled = false, auto_recycle = false, allow_productivity = false,
		icon = "__angelsbioprocessinggraphics__/graphics/icons/" .. icon .. ".png", icon_size = 32,
		subgroup = subgroup, order = order, categories = categories, energy_required = time,
		ingredients = {{ type = "item", name = ingredient, amount = amount }},
		results = {{ type = "item", name = product, amount = yield }},
	}
end

local fruit = recipe("paranoidal-okarinom-fruit", "solid-fruit", sorting.subgroup, (sorting.order or "ac") .. "-fruit",
	{ "angels-bio-processor" }, 4, "angels-temperate-3", 20, "angels-solid-fruit", 4)
data:extend({ fruit })
farming.effects[#farming.effects + 1] = { type = "unlock-recipe", recipe = fruit.name }

-- A manufactured garden provides the first sowing without relying on a random seed result.
local garden = raw.recipe["temperate-garden-generation"]
local extractor = raw.recipe["angels-temperate-garden-a"]
if garden and extractor and raw.item["angels-temperate-3-seed"] then
	local seeds = recipe("paranoidal-okarinom-seed-selection", "temperate-3-seed", "angels-farming-temperate-seed", "ac-selection",
		{ "angels-seed-extractor" }, extractor.energy_required, "angels-temperate-garden", 1, "angels-temperate-3-seed", 5)
	data:extend({ seeds })
	farming.effects[#farming.effects + 1] = { type = "unlock-recipe", recipe = seeds.name }
end

local item = raw.item["angels-solid-fruit"]
local origin = { "item-description.paranoidal-okarinom-fruit-source" }
item.localised_description = item.localised_description and { "", item.localised_description, "\n", origin } or origin
farming.localised_description = { "paranoidal-bio-progression.temperate-farming-1" }
