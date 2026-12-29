-- Переработка Recycler по правилам Quality 2.0: пересборка после всех правок рецептов (аудит 2026-10-13,
-- review/recycling-audit-20261013). Quality в data-updates берёт любой рецепт с одним предметным
-- результатом, при нескольких выигрывает случайный, а переименования Bob/Angels/zzz оставляют
-- дубли со старыми ID. Отсюда шлак -> ториевая руда, щебень -> бетон, сады -> уран и т. п.
--
-- Правило: у каждого предмета ровно один рецепт «<предмет>-recycling».
--   * Разбор на ингредиенты — только из доступного игроку сборочного рецепта этого предмета.
--   * Сырьё, плавка, литьё, сплавы, химия, переработка руды, фермы, побочные продукты, скрытые
--     предметы, предметы из рецептов с продуктивностью — самопереработка Quality: 25% того же предмета.
-- Чистые рецепты переработки заменяются. Совмещённые маршруты остаются у их авторов.
-- Retire closed branches even without Recycler. Keep metadata used by self-recycling below.
local retired_recycling_source = require("removals.legacy-materials")
require("tweaks.recipe.resin-balance") -- only recipes retained by the retirement pass
-- Merge before indexing items. Otherwise sand-recycling and the Angel recipe
-- can both claim the same input after the final ingredient rename.
require("tweaks.recipe.sand-merge")
if not mods["recycler"] then return end

local recycling = require("__recycler__.recycling")
local raw = data.raw
local recipes = raw.recipe

local routes = require("tweaks.recipe.recycling-categories")
local is_recycling, is_pure_recycling = routes.any, routes.pure
local main_category = bobmods.lib.recipe.get_category

-- Из рецептов этих категорий предмет разбирается на ингредиенты (сборочные автоматы и руки).
local assembly = {
	["crafting"] = true, ["advanced-crafting"] = true, ["crafting-with-fluid"] = true,
	["basic-crafting"] = true, ["electronics"] = true, ["electronics-machine"] = true,
	["electronics-with-fluid"] = true, ["satellite-crafting"] = true,
	["paranoidal-structure-crafting"] = true,
	["angels-barreling-pump"] = true, -- полная бочка -> пустая бочка, как в ванили
}
-- Решение пользователя 2026-10-13: эти рецепты не сборочные, но предметы разбираются на компоненты.
local decomposed_processing = {
	["nuclear-fuel"] = true, ["angels-nuclear-fuel"] = true, ["angels-nuclear-fuel-2"] = true,
	["clowns-hypernuclear-fuel"] = true, ["clowns-turbonuclear-fuel"] = true,
	["clowns-radiothermal-fuel"] = true, ["clowns-superradiothermal-fuel"] = true,
	["clowns-ultraradiothermal-fuel"] = true,
	["atomic-bomb"] = true, ["bob-heat-shield-tile"] = true,
	["bet-fuel-1-full"] = true, ["bet-fuel-2-full"] = true, ["bet-fuel-3-full"] = true, ["bet-fuel-4-full"] = true,
}
-- Источник разбора, хотя автор мода выключил его для Quality (auto_recycle = false): основной
-- рецепт скрыт в Paranoidal, этот остался единственным (решение 2026-10-13).
local auto_recycle_override = {["electronic-circuit-wood"] = true, ["bob-phenolic-board"] = true}
-- Factorio 2.1 (решение пользователя G23 «А», 2026-11-03): ваниль 2.1 скрыла рецепт пистолета и выключила ему
-- переработку (auto_recycle = false); в сборке он доступен, и пистолет разбирается на ингредиенты, как в 2.0.
-- Остальные рецепты, которым ваниль 2.1 выключила переработку (сталь, кирпич, взрывчатка, огнемётные
-- боеприпасы, крекинг, бочки), в сборке не сборочные: их предметы и в 2.0 шли в самопереработку.
auto_recycle_override["pistol"] = true
-- Сплавы (решение 2026-10-13) и прочие материалы: всегда самопереработка, даже при сборочном рецепте.
local always_self = {
	["bob-brass-alloy"] = true, ["bob-bronze-alloy"] = true, ["bob-cobalt-steel-alloy"] = true,
	["bob-copper-tungsten-alloy"] = true, ["bob-gunmetal-alloy"] = true, ["bob-invar-alloy"] = true,
	["bob-nitinol-alloy"] = true, ["bob-solder"] = true, ["ingot-sodium-lead-alloy"] = true,
	["wood"] = true, ["coal"] = true, ["stone"] = true,
	-- Литьё дешевле ручного рецепта: разбор по ручному давал пластик x10 и древесную массу x17
	-- (аудит эксплойтов 2026-10-15, решение пользователя).
	["bob-plastic-pipe"] = true, ["bob-plastic-pipe-to-ground"] = true, ["bob-wooden-board"] = true,
}
-- Без переработки: предметы с сохранённым содержимым (фабрики Factorissimo)
-- и планировщики (решение пользователя 2026-10-17: их переработка не нужна).
local excluded = {
	["factory-1-instantiated"] = true, ["factory-2-instantiated"] = true, ["factory-3-instantiated"] = true,
	["factory-4-instantiated"] = true,
	["blueprint"] = true, ["blueprint-book"] = true, ["deconstruction-planner"] = true, ["upgrade-planner"] = true,
	-- Валюты форка Yuoki (решение пользователя 2026-10-24): знаки, репутация, УК-A2 и символы
	-- господства без качества, переработка дала бы им качество через самопереработку.
	["y_rwtechsign"] = true, ["ypfw_trader_sign"] = true, ["y_greensign"] = true, ["ye_science_blue"] = true,
	["y-fame"] = true, ["y-unicomp-a2"] = true, ["y-infused-uca2"] = true,
	["ye_science_ultimate"] = true, ["y_trade_ultimate"] = true, ["ye_green_ultimate"] = true,
}
-- Как в Quality: эти рецепты не разбираются никогда.
local quality_excluded = {["tungsten-carbide"] = true, ["superconductor"] = true, ["biolab"] = true}

local function sorted_keys(map)
	local keys = {}
	for key in pairs(map) do keys[#keys + 1] = key end
	table.sort(keys)
	return keys
end

-- Все предметы всех типов.
local items = {}
for _, type_name in ipairs(sorted_keys(defines.prototypes.item)) do
	for name, item in pairs(raw[type_name] or {}) do
		if not items[name] then items[name] = item end
	end
end

-- A void placeholder must not veto an assembly path. Native fractional
-- products can have zero whole items but still yield a real item.
local function output_item(row)
	if type(row) ~= "table" or (row.type or "item") ~= "item" then return end
	if (row.independent_probability or 1) <= 0 or (row.probability or 1) <= 0 then return end
	local interval = row.shared_probability
	if interval and interval.max <= interval.min then return end
	local count = row.amount or row.amount_max or row[2]
	if count and count <= 0 and (row.extra_count_fraction or 0) <= 0 then return end
	return row.name or row[1]
end

-- Сырьё: добывается из ресурсов, деревьев, рыбы и камней.
local natural = {}
local function add_minable(minable)
	if type(minable) ~= "table" then return end
	if type(minable.result) == "string" then natural[minable.result] = true end
	for _, product in pairs(minable.results or {}) do
		local name = output_item(product)
		if name then natural[name] = true end
	end
end
for _, kind in ipairs({"resource", "tree", "fish", "plant"}) do
	for _, entity in pairs(raw[kind] or {}) do add_minable(entity.minable) end
end
for _, entity in pairs(raw["simple-entity"] or {}) do
	if entity.count_as_rock_for_filtered_deconstruction then add_minable(entity.minable) end
end

-- Для разбора нужна доступная технология, а для защиты от циклов с
-- продуктивностью учитываем и скрытые открытия, возможные по скрипту.
local unlocked, any_unlock, research_bonus = {}, {}, {}
for _, technology in pairs(raw.technology or {}) do
	local visible = technology.hidden ~= true and technology.enabled ~= false
	for _, effect in pairs(technology.effects or {}) do
		if effect.type == "unlock-recipe" and effect.recipe then
			any_unlock[effect.recipe] = true
			if visible then unlocked[effect.recipe] = true end
		elseif effect.type == "change-recipe-productivity" and effect.recipe and (effect.change or 0) > 0 then
			-- A positive research effect is independent of permission to fit modules.
			research_bonus[effect.recipe] = true
		end
	end
end

-- Предметы из доступного рецепта с продуктивностью: только самопереработка (решение пользователя
-- 2026-10-18). Иначе «сборка с продуктивностью -> разбор» — петля, в которой модули качества
-- поднимают предмет почти даром.
local productive, reverse_of_dropped = {}, 0
local removed, retired_names = 0, {}
local recipe_names = sorted_keys(recipes)
for _, name in ipairs(recipe_names) do
	local recipe = recipes[name]
	-- G23 «А»: 2.0 decomposition never follows reverse-recipe hints.
	if recipe.recycle_to_ingredients_of ~= nil then
		recipe.recycle_to_ingredients_of = nil
		reverse_of_dropped = reverse_of_dropped + 1
	end
	if is_pure_recycling(recipe) then
		recipes[name], retired_names[name] = nil, true
		removed = removed + 1
	end
end

-- Единственный предметный результат рецепта: имя и количество, иначе nil.
local function single_item(recipe)
	local results = recipe.results
	if type(results) ~= "table" then return nil end
	local found, count
	for _, product in pairs(results) do
		if type(product) ~= "table" then return nil end
		-- Жидкий результат: предмет здесь побочный продукт (шлак при переработке руды и т. п.).
		if (product.type or "item") ~= "item" then return nil end
		if found then return nil end
		found = product.name or product[1]
		count = product.amount or product[2]
		if not count and product.amount_min and product.amount_min == product.amount_max then count = product.amount_min end
		if type(found) ~= "string" or type(count) ~= "number" or count <= 0 then return nil end
		if (product.independent_probability or 1) ~= 1 or (product.probability or 1) ~= 1 then return nil end
		-- A shared roll is not an unconditional output even when the independent
		-- probability is omitted. Do not use a conditional yield as a divisor.
		local interval = product.shared_probability
		if interval and (interval.min ~= 0 or interval.max ~= 1) then return nil end
		if (product.extra_count_fraction or 0) ~= 0 then return nil end
	end
	return found, count
end

local function ingredients_ok(recipe, item_name)
	if type(recipe.ingredients) ~= "table" then return false, 0 end
	local count, seen = 0, {}
	for _, ingredient in pairs(recipe.ingredients) do
		if type(ingredient) ~= "table" then return false, 0 end
		local name, amount = ingredient.name or ingredient[1], ingredient.amount or ingredient[2]
		if type(amount) ~= "number" or amount <= 0 then return false, 0 end
		if (ingredient.type or "item") == "item" then
			local item = items[name]
			if name == item_name or not item or item.hidden or item.parameter or seen[name] then return false, 0 end
			if ingredient.result_count and (type(ingredient.result_count) ~= "number" or ingredient.result_count <= 0) then
				return false, 0
			end
			seen[name], count = true, count + 1
		elseif ingredient.type ~= "fluid" or not (raw.fluid and raw.fluid[name]) then
			return false, 0
		end
	end
	return count > 0, count
end

-- Кандидаты на разбор, признак «предмет делается переработкой/плавкой/химией» и предметы,
-- которые игрок вообще может получить рецептом или добычей.
local candidates, processed, obtainable = {}, {}, {}
for name in pairs(natural) do obtainable[name] = true end
for _, name in ipairs(recipe_names) do
	local recipe = recipes[name]
	if recipe and recipe.hidden then
		-- A scripted, hidden process can still be enabled by a technology.
		-- It cannot nominate a bill, but its yield can close a productivity loop.
		if (recipe.allow_productivity or research_bonus[name]) and (recipe.enabled ~= false or any_unlock[name])
			and not is_recycling(recipe) then
			for _, product in ipairs(recipe.results or {}) do
				local id = output_item(product)
				if id then productive[id] = true end
			end
		end
	elseif recipe then
		local category = main_category(recipe)
		local reverse = is_recycling(recipe)
		local allowed = (assembly[category] or decomposed_processing[name]) and not reverse
		local available = recipe.enabled ~= false or unlocked[name]
		-- A locked legacy conversion with no owner is not another supply route.
		-- Be conservative about hidden unlocks for the productivity veto only.
		local mark_processed = available and not allowed and category ~= "parameters"
		local productive_source = not reverse and (recipe.allow_productivity or research_bonus[name])
			and (available or any_unlock[name])
		for _, product in pairs(type(recipe.results) == "table" and recipe.results or {}) do
			local item_name = output_item(product)
			if item_name then
				if available then obtainable[item_name] = true end
				if mark_processed then processed[item_name] = true end
				if productive_source then productive[item_name] = true end
			end
		end
		if available and category ~= "parameters" and allowed then
			local item_name = single_item(recipe)
			local main = recipe.main_product
			local ok, count = false, 0
			if item_name then ok, count = ingredients_ok(recipe, item_name) end
			if ok and (main == nil or main == "" or main == item_name)
				and (recipe.auto_recycle ~= false or auto_recycle_override[name]) and recipe.subgroup ~= "empty-barrel"
				and not quality_excluded[name]
				and not (string.find(name, "science", 1, true) and string.find(name, "pack", 1, true)) then
				local best = candidates[item_name]
				local rank = name == item_name and 0 or 1
				if not best or rank < best.rank or (rank == best.rank and
					(count > best.count or (count == best.count and recipe.name < best.recipe.name))) then
					candidates[item_name] = {recipe = recipe, rank = rank, count = count}
				end
			end
		end
	end
end

-- Источник разбора: основной рецепт (имя = предмет); без него — только если предмет не делается
-- переработкой, и тогда рецепт с наибольшим числом предметных ингредиентов (не распаковка рулона).
local function source_of(item_name)
	local best = candidates[item_name]
	return best and (best.rank == 0 or not processed[item_name]) and best.recipe or nil
end

local function any_recipe() return true end

-- Factorio 2.1 (решение пользователя G20 «А», 2026-11-03): время переработки как в 2.0. Генератор 2.1
-- (__recycler__/recycling.lua, changelog 2.1.13) делит время на число предметов результата исходного рецепта (самопереработка —
-- рецепта с именем предмета), берёт время у recycle_to_ingredients_of и не опускает его ниже 0,0011 с; 2.0
-- (__quality__/prototypes/recycling.lua) брал время самого исходного рецепта (самопереработка — рецепта с именем
-- предмета, без него 0,5 с) / 16. Результаты и выход не меняются.
local function restore_time_2_0(key, recipe)
	local result = recipes[key]
	local seconds = ((recipe and recipe.energy_required) or 0.5) / 16
	-- RecipePrototype::energy_required должно быть > 0.001: с меньшим значением не загрузился бы и 2.0, остаётся время 2.1.
	if result and seconds > 0.001 then result.energy_required = seconds end
end

-- The native 2.1 generator reads explicit item types and named products.
-- Normalise legacy rows on a private view, never on a live crafting recipe.
local function generator_input(recipe)
	local copy
	if recipe.auto_recycle == false and auto_recycle_override[recipe.name] then
		copy = table.deepcopy(recipe)
		copy.auto_recycle = true
	end
	for _, field in ipairs({"results", "ingredients"}) do
		for index, row in pairs(recipe[field]) do
			local fixed_range = field == "results" and row.amount_min and row.amount_min == row.amount_max
			if fixed_range or not row.type or not row.name or row[1] or row[2] then
				copy = copy or table.deepcopy(recipe)
				local named = copy[field][index]
				named.type, named.name, named.amount = row.type or "item", row.name or row[1], row.amount or row[2]
				if fixed_range then
					named.amount, named.amount_min, named.amount_max = row.amount_min, nil, nil
				end
				named[1], named[2] = nil, nil
			end
		end
	end
	return copy or recipe
end

local function generate_from(recipe, item_name)
	local key = item_name .. "-recycling"
	local ok, failure = pcall(recycling.generate_recycling_recipe, generator_input(recipe), any_recipe)
	if not ok then log("Paranoidal: cannot reverse " .. recipe.name .. ": " .. tostring(failure)) end
	local result = recipes[key]
	if not ok or not result or type(result.results) ~= "table" or not next(result.results) then
		recipes[key] = nil
		return false
	end
	local inputs = result.ingredients
	local input = inputs and inputs[1]
	if not (input and #inputs == 1 and (input.type or "item") == "item"
		and (input.name or input[1]) == item_name and (input.amount or input[2] or 1) == 1
		and is_pure_recycling(result)) then
		recipes[key] = nil
		return false
	end
	local components = {}
	for _, part in ipairs(recipe.ingredients) do
		if (part.type or "item") == "item" then components[part.name or part[1]] = true end
	end
	local returned = false
	for _, product in pairs(result.results) do
		local name = product.name or product[1]
		local item = items[name]
		if output_item(product) then returned = true end
		if not components[name] or (product.type or "item") ~= "item" or not item or item.hidden then
			recipes[key] = nil
			return false
		end
	end
	if not returned then recipes[key] = nil; return false end
	restore_time_2_0(key, recipe)
	return true
end

-- Название, которое находится в локали при любых ID: первый существующий ключ.
local function display_name(item)
	local names = {"?"}
	if item.localised_name then names[#names + 1] = table.deepcopy(item.localised_name) end
	names[#names + 1] = {"item-name." .. item.name}
	if type(item.place_result) == "string" and item.place_result ~= "" then
		names[#names + 1] = {"entity-name." .. item.place_result}
	end
	if type(item.place_as_equipment_result) == "string" and item.place_as_equipment_result ~= "" then
		names[#names + 1] = {"equipment-name." .. item.place_as_equipment_result}
	end
	if type(item.place_as_tile) == "table" and type(item.place_as_tile.result) == "string" then
		names[#names + 1] = {"tile-name." .. item.place_as_tile.result}
	end
	names[#names + 1] = {"entity-name." .. item.name}
	names[#names + 1] = item.name
	return names
end

-- Keep old recycling IDs for dormant space hulls. Use the normal Recycler generator,
-- but do not enable these recipes or add technology unlocks outside the integrations.
local dormant = {}
if mods["Paranoidal-factorissimo-4"] then
	for tier = 1, 3 do
		local name = "space-factory-" .. tier
		local source = recipes[name]
		if source and source.hidden and source.enabled == false and source.auto_recycle == false
			and items[name] and items[name].auto_recycle == false then
			dormant[name .. "-recycling"] = true
		end
	end
end
-- Sodium counts from recipe-presentation-items sit under Recycler's front arrow.
local sodium_badges = {
	["angels-solid-disodium-phosphate"] = "__base__/graphics/icons/signal/signal_2.png",
	["angels-solid-tetrasodium-pyrophosphate"] = "__base__/graphics/icons/signal/signal_4.png",
}
local decomposed, self_made, skipped = 0, 0, 0
local required_slots = 0
for _, name in ipairs(sorted_keys(items)) do
	local item = items[name]
	local key = name .. "-recycling"
	-- Non-pure recipes survived the removal pass intentionally. An ID such as
	-- scrap-recycling is already occupied; never replace it with a self recipe.
	if recipes[key] or excluded[name] or item.parameter or (item.auto_recycle == false and not dormant[key]) or string.find(name, "creative-mod", 1, true)
		or (item.hidden and not obtainable[name] and not dormant[key]) then
		-- В том числе скрытые предметы без доступного источника.
		skipped = skipped + 1
	else
		local source
		if not (item.hidden or natural[name] or always_self[name] or productive[name]) then source = source_of(name) end
		if source and generate_from(source, name) then
			decomposed = decomposed + 1
			-- Fractional products still occupy distinct output slots. Count
			-- the generated item rows, not fluids in the source recipe.
			required_slots = math.max(required_slots, #recipes[key].results)
		elseif name:sub(-7) == "-barrel" then
			-- Как в Quality: бочки без рецепта наполнения не перерабатываются.
			skipped = skipped + 1
		else
			recipes[key] = nil
			recycling.generate_self_recycling_recipe(item)
			local original = recipes[name]
			local retired = not original and retired_recycling_source[name]
			local result = recipes[key]
			if not result then
				log("Paranoidal: Recycler did not generate " .. key)
				skipped = skipped + 1
			else
				if retired then
					result.crafting_machine_tint = retired.crafting_machine_tint or result.crafting_machine_tint
					-- If the 2.0 time is invalid, keep the same native 2.1 minimum.
					if (retired.energy_required or 0.5) / 16 <= 0.001 then result.energy_required = 0.0011 end
				end
				-- Only move the generated copy, not the item or its crafting recipe.
				local badge = sodium_badges[name] and result.icons[3]
				if badge and badge.icon == sodium_badges[name] then badge.shift = {-9, -9} end
				restore_time_2_0(key, original or retired)
				self_made = self_made + 1
			end
		end
		if recipes[key] then recipes[key].localised_name = {"recipe-name.recycling", display_name(item)} end
	end
end
-- Factorio 2.1: генератор Recycler создаёт рецепты выключенными и открывает их скрытыми эффектами
-- исследования «recycling». В 2.0 переработка была доступна с начала (на этом стоят переработчики 1–3),
-- поэтому рецепты включены, а скрытые открытия рецептов переработки (и висящие — на удалённые
-- рецепты переработки) убраны из всех исследований.
if not mods["space-age"] and required_slots > 0 then
	for _, id in ipairs({"recycler-1", "recycler-2", "recycler-3", "recycler"}) do
		local machine = raw.furnace[id]
		if machine and machine.result_inventory_size < required_slots then
			machine.result_inventory_size = required_slots
		end
	end
end
local recycling_names = {}
-- Clamp just the recovered hull after regeneration. Other materials keep their native quality rolls.
local factory_hulls = mods["Paranoidal-factorissimo-4"] and {
	["factory-1"] = true, ["factory-2"] = true, ["factory-3"] = true, ["factory-4"] = true,
	["space-factory-1"] = true, ["space-factory-2"] = true, ["space-factory-3"] = true,
}
for name, recipe in pairs(recipes) do
	if is_recycling(recipe) then
		if factory_hulls then
			local products
			for index, product in ipairs(recipe.results or {}) do
				if (product.type or "item") == "item" and factory_hulls[product.name or product[1]] then
					products = products or table.deepcopy(recipe.results)
					local hull = products[index]
					hull.quality_min, hull.quality_max = "normal", "normal"
					hull.affected_by_quality = false
				end
			end
			if products then recipe.results = products end
		end
		if is_pure_recycling(recipe) then
			recipe.enabled = not dormant[name]
			recycling_names[name] = true
		end
	end
end
local unlocks_dropped = require("tweaks.technology.unlock-batch").remove_where(function(target)
	return recycling_names[target] or (not recipes[target] and (retired_names[target] or target:sub(-10) == "-recycling"))
end)
log("Paranoidal: recycling rebuilt: removed " .. removed .. ", decomposed " .. decomposed
	.. ", self-recycling " .. self_made .. ", skipped " .. skipped .. ", recycling unlocks dropped " .. unlocks_dropped
	.. ", recycle_to_ingredients_of dropped " .. reverse_of_dropped)
