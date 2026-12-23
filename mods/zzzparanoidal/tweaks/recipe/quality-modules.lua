-- Ветка качества (решение пользователя): модули качества дешевле и раньше.
-- Модуль 1 — сразу после логистической науки, рецепт из ранней электроники.
-- Модуль 2 — сразу после химической науки, рецепт из модулей 1 и схем.
-- Модули 3–5 получают прежний рецепт предыдущего тира (2 модуля предыдущего тира + его схемы);
-- схемы модулей качества открываются вместе с модулем, где используются.
if not mods["quality"] then return end

local recipes, technologies = data.raw.recipe, data.raw.technology

local function item(name, amount) return { type = "item", name = name, amount = amount } end

local api = bobmods.lib.recipe
local function early_tier(name, parents, inputs)
	local technology = technologies[name]
	if not (recipes[name] and technology) then return end
	for _, parent in ipairs(parents) do if not technologies[parent] then return end end
	-- Don't move research ahead of the old bill when its replacement is incomplete.
	if api.set_ingredients(name, inputs) then technology.prerequisites = parents end
end
-- «Контроль качества 10» добавляет ic-more-qualities позже.
early_tier("quality-module", { "logistic-science-pack" }, {
	item("electronic-circuit", 10), item("bob-basic-circuit-board", 5),
	item("bob-tinned-copper-cable", 10), item("bob-bronze-alloy", 5),
})

-- Сдвиг рецептов на тир вверх: снимок до изменений, предыдущий модуль заменяется на свой тир.
local tiers = { "quality-module", "quality-module-2", "quality-module-3", "bob-quality-module-4", "bob-quality-module-5" }
-- zzz прячет модули вне набора Beta 8, а ic-more-qualities открывает этот ряд позже, в своём
-- data-final-fixes. Открываем его здесь при том же условии, чтобы пересборка переработки
-- (quality-recycling-refresh) видела модули видимыми и разбирала их и их потребителей.
-- Качество включено, если есть ic-more-qualities и его галочка «Paranoidal: качество» не снята
-- (с браком и без брака одинаково). Иначе — игра без качества, см. конец файла.
local quality_setting = settings.startup["ic-more-qualities-quality"]
local quality_on = mods["ic-more-qualities"] ~= nil and (quality_setting == nil or quality_setting.value ~= false)
if quality_on then
	for _, name in ipairs(tiers) do
		if data.raw.module[name] then data.raw.module[name].hidden = false end
		if recipes[name] then recipes[name].hidden = false end
	end
end
-- Явный номер первого модуля после «Контроля качества 10»; единое название для всех тиров.
for level, name in ipairs(tiers) do
	local technology = technologies[name]
	if technology then
		technology.localised_name = { "", { "technology-name.quality-module" }, " " .. level }
	end
end
-- Work downwards: each donor still has its original bill. Don't install
-- a foreign bill if the donor no longer consumes the expected lower tier.
for index = #tiers, 3, -1 do
	local recipe, source = recipes[tiers[index]], recipes[tiers[index - 1]]
	if recipe and source and data.raw.module[tiers[index - 1]] then
		local slot, conflict
		for i, ingredient in ipairs(source.ingredients or {}) do
			if (ingredient.type or "item") == "item" then
				local name = ingredient.name or ingredient[1]
				if name == tiers[index - 1] or (name == tiers[index - 2] and slot) then conflict = true; break end
				if name == tiers[index - 2] then slot = i end
			end
		end
		if slot and not conflict then
			local inputs = table.deepcopy(source.ingredients)
			local previous = inputs[slot]
			local before = previous.amount or previous[2]
			if previous.ignored_by_stats then
				previous.ignored_by_stats = previous.ignored_by_stats == before and 2 or math.min(2, previous.ignored_by_stats)
			end
			previous.type, previous.name, previous.amount = "item", tiers[index - 1], 2
			previous[1], previous[2] = nil, nil
			api.set_ingredients(recipe.name, inputs)
		end
	end
end
early_tier("quality-module-2", { "quality-module", "chemical-science-pack" }, {
	item("quality-module", 2), item("advanced-circuit", 5), item("electronic-circuit", 10),
})

-- A partial donor chain can leave a processor in its old tier. Move it only
-- if the first actual consumer is now the intended next tier.
local processors = { "bob-quality-processor", "bob-quality-processor-2", "bob-quality-processor-3" }
local moves, first_use = {}, {}
for _, tier in ipairs(tiers) do
	local recipe = recipes[tier]
	for _, part in ipairs(recipe and recipe.ingredients or {}) do
		local id = part.name or part[1]
		if id and (part.type or "item") == "item" and not first_use[id] then first_use[id] = tier end
	end
end
for grade, name in ipairs(processors) do
	if first_use[name] == tiers[grade + 2] then moves[#moves + 1] = {name, {first_use[name]}} end
end
-- Display the processor before its module, without moving other effects.
require("tweaks.technology.unlock-batch").apply(moves, false, true)

-- Схемы во вкладке «Модули» — одним рядом (Bob раскладывает их по трём подгруппам-строкам).
for _, name in ipairs(processors) do
	if data.raw.item[name] and data.raw["item-subgroup"]["bob-module-intermediates-2"] then
		data.raw.item[name].subgroup = "bob-module-intermediates-2"
	end
end

-- Гармонические кристаллы в схемах: 1 — без кристалла, 2 — малый, 3 — средний.
local crystal = {
	["bob-quality-processor"] = false,
	["bob-quality-processor-2"] = "angels-crystal-splinter-harmonic",
	["bob-quality-processor-3"] = "angels-crystal-shard-harmonic",
}
for recipe_name, replacement in pairs(crystal) do
	local recipe = recipes[recipe_name]
	if recipe and (replacement == false or data.raw.item[replacement]) then
		local inputs, changed = {}, false
		for _, ingredient in ipairs(recipe.ingredients or {}) do
			local name = ingredient.name or ingredient[1]
			if ingredient.type ~= "fluid" and name and name:find("^angels%-crystal%-.+%-harmonic$") then
				changed = changed or name ~= replacement
				if replacement then
					local copy = table.deepcopy(ingredient)
					copy.type, copy.name, copy.amount = "item", replacement, copy.amount or copy[2]
					copy[1], copy[2] = nil, nil
					inputs[#inputs + 1] = copy
				end
			else
				inputs[#inputs + 1] = ingredient
			end
		end
		-- Several harmonic inputs can become a single cost of the same item.
		if changed then api.set_ingredients(recipe_name, inputs) end
	end
end

-- Игра без качества (галочка «Paranoidal: качество» снята или ic-more-qualities отключён):
-- модули качества, их схемы и исследования качества скрыты; рецепты Bob, где был модуль
-- качества (плазменная турель 4, оборудование BET), обходятся без него, как Bob без модулей
-- качества; зависимые исследования получают предков скрытого исследования.
if not quality_on then
	local items = {}
	for _, name in ipairs(processors) do items[name] = true end
	for _, name in ipairs(tiers) do items[name] = true end
	for name, recipe in pairs(recipes) do
		if not items[name] and recipe.ingredients then
			local inputs
			for index, ingredient in ipairs(recipe.ingredients) do
				if ingredient.type ~= "fluid" and items[ingredient.name or ingredient[1]] then
					if not inputs then
						inputs = {}
						for i = 1, index - 1 do inputs[i] = recipe.ingredients[i] end
					end
				elseif inputs then
					inputs[#inputs + 1] = ingredient
				end
			end
			if inputs then recipe.ingredients = inputs end
		end
	end
	for name in pairs(items) do
		local prototype = data.raw.module[name] or data.raw.item[name]
		if prototype then prototype.hidden = true end
		if recipes[name] then recipes[name].hidden = true; recipes[name].enabled = false end
	end
	local hidden = {}
	for _, name in ipairs({ "quality-module", "quality-module-2", "quality-module-3", "bob-quality-module-4",
		"bob-quality-module-5", "epic-quality", "legendary-quality" }) do
		local technology = technologies[name]
		if technology then
			hidden[name] = true
			technology.hidden = true
			technology.enabled = false
			technology.hidden_in_factoriopedia = true
		end
	end
	for name, technology in pairs(technologies) do
		if not hidden[name] and technology.prerequisites then
			local prerequisites, seen, changed = {}, { [name] = true }, false
			local function add(prerequisite)
				if seen[prerequisite] then return end
				seen[prerequisite] = true
				if hidden[prerequisite] then
					changed = true
					for _, parent in ipairs(technologies[prerequisite].prerequisites or {}) do add(parent) end
				else
					prerequisites[#prerequisites + 1] = prerequisite
				end
			end
			for _, prerequisite in ipairs(technology.prerequisites) do add(prerequisite) end
			if changed then technology.prerequisites = prerequisites end
		end
	end
end
