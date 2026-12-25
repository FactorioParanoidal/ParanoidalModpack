local util = require("util")

local make_layered_icon = require("data.icon")

local function crushing_category()
	for _, name in pairs({"kr-crushing", "crushing"}) do
		if data.raw["recipe-category"][name] then
			return name
		end
	end
end

local function make_crane_recipe(recipeName, newName, wide)
	local scale = wide and 16 or 5.5
	local recipe = util.table.deepcopy(data.raw["recipe"][recipeName])
	if recipe.icon or recipe.icons then
		make_layered_icon(recipe, wide)
	end
	recipe.name = newName
	recipe.localised_name, recipe.localised_description = nil, nil
	-- The fork prices an unspecified base recipe as one second, not the engine's 0.5 s default.
	recipe.energy_required = (recipe.energy_required or 1) * scale
	recipe.results = {{type = "item", name = newName, amount = 1}}
	recipe.main_product = nil
	recipe.enabled = false
	recipe.subgroup = "inserter-cranes"
	-- The recipe is already a private copy. Keep quality limits, fluidbox
	-- indices and temperatures rather than rebuilding from just three fields.
	local ingredients = recipe.ingredients or {}
	for _, v in ipairs(ingredients) do
		v.type, v.name = v.type or "item", v.name or v[1]
		v.amount = math.ceil((v.amount or v[2]) * scale)
		v[1], v[2] = nil, nil
		if v.ignored_by_stats then v.ignored_by_stats = math.ceil(v.ignored_by_stats * scale) end
	end
	data:extend({recipe})
	-- add k2 crushing recipe
	local category = mods["Krastorio2"] and crushing_category()
	if category then
		local crushing_recipe = {
			type = "recipe",
			name = newName .. "-to-parts",
			icon = "__base__/graphics/icons/inserter.png",
			icon_size = 64,
			categories = {category},
			subgroup = "inserter-cranes",
			hide_from_player_crafting = true,
			always_show_made_in = true,
			allow_as_intermediate = false,
			allow_intermediates = false,
			energy_required = 1,
			enabled = true,
			ingredients = {
				{type = "item", name = newName, amount = 1}
			},
			results = {}
		}
		for _, v in pairs(ingredients) do
			if v.type == "item" then
				table.insert(crushing_recipe.results, {type = "item", name = v.name, amount = v.amount, independent_probability = 0.65})
			end
		end
		data:extend({crushing_recipe})
	end
end

return make_crane_recipe
