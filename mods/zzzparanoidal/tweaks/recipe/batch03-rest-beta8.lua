-- Пачка 03 «Остаток науки», решение пользователя (сверка Beta 8 → 2.0, 2026-10-11).
-- Возвращаем Beta 8 только в отмеченных отличиях. Насадка mk5 — в prototypes/recipe/mining-drill-bit.lua.
require("__zzzparanoidal__.paralib")

local function item(name, amount) return { type = "item", name = name, amount = amount } end

local capacity = (settings.startup["bet-capacity-multiplier"] or {}).value or 1
local mk3_batteries = math.floor(750 * capacity + 0.9)
local recipes = {
	["bob-nitinol-gear-wheel"] = { ingredients = { item("bob-nitinol-alloy", 1) } },
	["bob-tungsten-gear-wheel"] = { ingredients = { item("tungsten-plate", 1) } },
	["bob-ultimate-underground-belt"] = { time = 0.5 },
	["bob-alien-orange-alloy"] = { ingredients = { item("bob-alien-artifact-orange", 1), item("steel-plate", 10) } },
	-- Аккумуляторный блок поезда МК3: ёмкость, батареи и зарядка Beta 8 (ниже и fuel_value).
	["bet-fuel-3-empty"] = { ingredients = {
		item("steel-plate", 6), item("advanced-circuit", 1), item("processing-unit", 1),
		item("low-density-structure", 1), item("bob-battery-3", mk3_batteries) } },
	["bet-fuel-3-full"] = { time = 1500 * capacity },
}
-- Логистические сундуки 2 снова требуют сундук 1-го уровня.
for _, chest in ipairs({ "active-provider", "buffer", "requester", "passive-provider", "storage" }) do
	recipes["bob-" .. chest .. "-chest-2"] = { ingredients = {
		item("processing-unit", 1), item("bob-brass-chest", 1), item("advanced-circuit", 3), item(chest .. "-chest", 1) } }
end

require("tweaks.recipe.fixed-bill").batch(recipes, "batch03")

-- 6 ГДж в 2.0 — следствие стака ракетного топлива 20; в Beta 8 было 3 ГДж.
if data.raw.item["bet-fuel-3-full"] then
	data.raw.item["bet-fuel-3-full"].fuel_value = (3 * capacity) .. "GJ"
end
local recycling = data.raw.recipe["bet-fuel-3-recycling"]
if recycling and recycling.results then
	local results = table.deepcopy(recycling.results)
	for _, product in ipairs(results) do
		if product.type == "item" and product.name == "battery" then
			product.amount = math.floor(750 * capacity * 0.9)
			product.amount_min, product.amount_max = nil, nil
		end
	end
	recycling.results = results
end

-- Переработка шлама 8–9 (Beta 8): в Angels 2.0 рецептов нет, создаём по образцу шлама 3.
local base = data.raw.recipe["angels-slag-processing-3"]
local tech = data.raw.technology["angels-slag-processing-3"]
if base and tech and data.raw["recipe-category"]["angels-crystallizing-2"] then
	local tints = base.icons and base.icons[2] and base.icons[3] and base.icons[4] and {
		top = base.icons[2].tint, mid = base.icons[3].tint, bot = base.icons[4].tint }
	local function slag(index, results)
		local name = "angels-slag-processing-" .. index
		if data.raw.recipe[name] then return end
		local names, loc = {}, {}
		for i, r in ipairs(results) do
			if not bobmods.lib.item.exists("item", r.name) then return end
			names[i] = r.name
			loc[i] = { "item-name." .. r.name }
		end
		local recipe = table.deepcopy(base)
		recipe.name, recipe.enabled = name, false
		bobmods.lib.recipe.set_main_category(recipe, "angels-crystallizing-2") -- Factorio 2.1: categories[1]
		recipe.energy_required = 8
		recipe.order = "0" .. index
		recipe.main_product = nil
		recipe.results = results
		recipe.localised_name = { "recipe-name.angels-slag_processing_" .. #results, table.unpack(loc) }
		recipe.icons = angelsmods.functions.create_liquid_recipe_icon(names, tints and table.deepcopy(tints))
		recipe.icon = nil
		data:extend({ recipe })
		paralib.bobmods.lib.tech.add_recipe_unlock("angels-slag-processing-3", recipe.name)
	end
	local function ore(name, probability) return { type = "item", name = name, amount = 1, independent_probability = probability } end
	slag(8, { ore("bob-cobalt-ore", 0.4), ore("tungsten-ore", 0.4) })
	slag(9, { ore("uranium-ore", 0.4), ore("angels-fluorite-ore", 0.2), ore("bob-thorium-ore", 0.005) })
else
	log("zzzparanoidal batch03: missing slag recipe, research or crystallizing category")
end
