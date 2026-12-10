-- Beta 8 normal: обычные боевые платформы, лаборатория II и шесть тиров miniloader → погрузчики.
-- Сохраняем объединённые погрузчики по ПР-033; в старших тирах — по два погрузчика предыдущего тира.
-- После Bob/Angels/OV.execute. Категории, свойства и оформление остаются 2.0.
local function item(name, amount)
	return { type = "item", name = name, amount = amount }
end

local ingredients = {
	["laser-turret"] = {
		item("steel-plate", 50), item("electronic-circuit", 25), item("battery", 40), item("electric-motor", 4),
	},
	["artillery-turret"] = {
		item("steel-plate", 60), item("concrete", 60), item("iron-gear-wheel", 40),
		item("advanced-circuit", 20), item("artillery-turret-prototype", 2),
	},
	["tank"] = {
		item("engine-unit", 32), item("steel-plate", 50), item("iron-gear-wheel", 15), item("advanced-circuit", 10),
	},
	["artillery-wagon"] = {
		-- Paranoidal: an artillery turret instead of 16 pipes (user decision 2026-10-27).
		item("engine-unit", 64), item("iron-gear-wheel", 10), item("artillery-turret", 1),
		item("advanced-circuit", 20), item("bob-invar-alloy", 40),
	},
	["power-armor"] = {
		item("processing-unit", 40), item("electric-engine-unit", 20), item("steel-plate", 40), item("modular-armor", 1),
	},
	["power-armor-mk2"] = {
		-- Нынешние модули II и их количества уже совпадали; сами модули остаются 2.0.
		item("efficiency-module-2", 25), item("speed-module-2", 25), item("processing-unit", 60),
		item("electric-engine-unit", 40), item("low-density-structure", 30), item("power-armor", 1),
	},
	["bob-basic-loader"] = {
		-- У базового miniloader в Beta 8 не было отдельного фильтрующего рецепта.
		item("bob-basic-underground-belt", 1), item("burner-inserter", 12),
	},
	["loader"] = {
		item("bob-basic-loader", 2), item("underground-belt", 1), item("steel-plate", 8), item("inserter", 8),
	},
	["fast-loader"] = {
		item("loader", 2), item("fast-underground-belt", 1), item("long-handed-inserter", 8),
	},
	["express-loader"] = {
		item("fast-loader", 2), item("express-underground-belt", 1), item("fast-inserter", 6),
	},
	["bob-turbo-loader"] = {
		item("express-loader", 2), item("turbo-underground-belt", 1), item("bob-turbo-inserter", 6),
	},
	["bob-ultimate-loader"] = {
		item("bob-turbo-loader", 2), item("bob-ultimate-underground-belt", 1), item("bob-express-inserter", 6),
	},
	["bob-lab-2"] = {
		-- Финальная цена Oberhaul/scienceoberhaul, не ранняя цена Bob.
		item("bob-turbo-bulk-inserter", 10), item("turbo-transport-belt", 10), item("processing-unit", 25), item("lab", 2),
	},
	["bob-gun-turret-3"] = {
		item("bob-gun-turret-2", 2), item("bob-steel-bearing", 10), item("bob-invar-alloy", 20), item("bob-brass-gear-wheel", 10),
	},
	-- Материалы снайперских МК2–3 — решение от 2026-10-29 (МК1 — tweaks/entity/warfare.lua).
	["bob-sniper-turret-2"] = {
		item("bob-sniper-turret-1", 2), item("bob-cobalt-steel-gear-wheel", 10), item("bob-glass", 10),
		item("bob-cobalt-steel-bearing", 10), item("bob-invar-alloy", 10),
	},
	["bob-sniper-turret-3"] = {
		item("bob-sniper-turret-2", 2), item("bob-titanium-gear-wheel", 20), item("bob-glass", 20),
		item("bob-titanium-bearing", 20), item("bob-titanium-plate", 20),
	},
	["bob-robot-brain-combat"] = {
		item("bob-basic-circuit-board", 1), item("bob-basic-electronic-components", 8), item("bob-solder", 5),
	},
	["bob-robot-brain-combat-2"] = {
		item("bob-circuit-board", 1), item("bob-basic-electronic-components", 10),
		item("bob-electronic-components", 2), item("bob-solder", 5),
	},
	["bob-robot-brain-combat-3"] = {
		item("bob-superior-circuit-board", 1), item("bob-basic-electronic-components", 4),
		item("bob-electronic-components", 2), item("bob-integrated-electronics", 1), item("bob-solder", 5),
	},
	["bob-robot-brain-combat-4"] = {
		item("bob-multi-layer-circuit-board", 1), item("bob-basic-electronic-components", 2),
		item("bob-electronic-components", 4), item("bob-integrated-electronics", 2),
		item("bob-processing-electronics", 1), item("bob-solder", 5),
	},
	["bob-robot-tool-combat-2"] = {
		-- Старое Bob glass соответствует bob-glass; оставшийся AAI glass не производится.
		item("bob-brass-alloy", 1), item("bob-brass-gear-wheel", 2), item("battery", 1), item("bob-glass", 1),
	},
	["bob-artillery-wagon-2"] = {
		item("artillery-wagon", 1), item("processing-unit", 20), item("bob-titanium-plate", 40),
		item("bob-titanium-bearing", 8), item("bob-titanium-gear-wheel", 12), item("bob-titanium-pipe", 16),
	},
}

for name, list in pairs(ingredients) do
	local recipe = data.raw.recipe[name]
	if recipe then
		recipe.ingredients = list
	end
end

-- Здесь цены Bob остаются в силе, кроме количества турелей предыдущего тира.
local turret_predecessors = {
	["bob-gun-turret-2"] = "gun-turret",
	["bob-gun-turret-4"] = "bob-gun-turret-3",
	["bob-gun-turret-5"] = "bob-gun-turret-4",
	["bob-artillery-turret-2"] = "artillery-turret",
	["bob-artillery-turret-3"] = "bob-artillery-turret-2",
}
for name, predecessor in pairs(turret_predecessors) do
	local recipe = data.raw.recipe[name]
	if recipe then
		for _, ingredient in ipairs(recipe.ingredients) do
			if ingredient.type == "item" and ingredient.name == predecessor then
				ingredient.amount = 2
				break
			end
		end
	end
end

for _, name in ipairs({ "bob-basic-loader", "loader", "fast-loader", "express-loader", "bob-turbo-loader", "bob-ultimate-loader" }) do
	if data.raw.recipe[name] then data.raw.recipe[name].energy_required = 1 end
end
