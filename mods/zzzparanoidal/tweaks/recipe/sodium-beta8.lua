-- Beta 8 normal: натрий, крафт-варка и бумага III по ПР-041.
-- Условия возврата катализаторов, статистика и диапазоны побочных продуктов остаются у исходных строк.
local bill = require("tweaks.recipe.fixed-bill")
local recipes = data.raw.recipe

local function replace_output(name, kind, id, replacement, amount)
	local recipe = recipes[name]
	local rows = recipe and recipe.results
	local found
	for index, row in ipairs(rows or {}) do
		if (row.type or "item") == kind and row.name == id then
			if found then return end -- Не сводим несколько независимых выходов в один.
			found = index
		end
	end
	if not found then return end
	local results = table.deepcopy(rows)
	local row = results[found]
	row.name = replacement
	if amount then row.amount, row.amount_min, row.amount_max = amount, nil, nil end
	bill.apply(name, {results = results, main_product = recipe.main_product == id and replacement or nil})
end
replace_output("angels-solid-sodium", "fluid", "steam", "angels-water-purified")
replace_output("angels-kraft-cooking-washing", "item", "angels-solid-wood-pulp", "angels-solid-wood-pulp", 30)

-- Старые источники соли и кислорода оставляем; отключаем только новый распад.
local decomposition = recipes["angels-solid-sodium-hypochlorite-decomposition"]
if decomposition then decomposition.enabled, decomposition.hidden = false, true end

-- Все три жидких входа требуют усовершенствованного химзавода. Не менять
-- время и категорию отдельно от переноса кислорода с выхода на вход.
local paper = recipes["angels-solid-paper-3"]
if not (paper and paper.ingredients and paper.results) then return end
local inputs, results, found = {}, {}, false
for _, row in ipairs(paper.ingredients) do
	if row.type ~= "fluid" or row.name ~= "angels-gas-oxygen" then inputs[#inputs + 1] = row end
end
table.insert(inputs, math.min(3, #inputs + 1), {type = "fluid", name = "angels-gas-oxygen", amount = 60})
for _, row in ipairs(paper.results) do
	if (row.type or "item") == "item" and row.name == "angels-solid-paper" then
		if found then return end
		row = table.deepcopy(row)
		row.amount, row.amount_min, row.amount_max = 6, nil, nil
		found = true
	end
	if row.type ~= "fluid" or row.name ~= "angels-gas-oxygen" then results[#results + 1] = row end
end
if found then
	bill.apply(paper.name, {category = "angels-advanced-chemistry", time = 4, ingredients = inputs, results = results})
end
