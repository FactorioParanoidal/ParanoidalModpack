-- Баланс партий после правок Beta 8, до пересборки рецептов переработки.
local recipes = data.raw.recipe
local private = require("__boblibrary__/private-list")

-- A late substitution can remove a row, introduce a second port, or leave
-- the original list shared with a sibling. Publish a complete batch or none.
local function resize(rows, kind, name, amount)
	local index
	for i, row in ipairs(rows or {}) do
		if (row.type or "item") == kind and (row.name or row[1]) == name then
			if index then return false end
			index = i
		end
	end
	if not index then return false end
	local row = rows[index]
	local old = row.amount or row[2]
	if type(old) ~= "number" or old <= 0 or row.amount_min or row.amount_max or row.shared_probability
		or (row.extra_count_fraction or 0) ~= 0 or (row.independent_probability or 1) ~= 1
		or (row.probability or 1) ~= 1 then return false end
	local part = table.deepcopy(row)
	part.type, part.name, part.amount = kind, name, amount
	part[1], part[2] = nil, nil
	for _, key in ipairs({"ignored_by_stats", "ignored_by_productivity"}) do
		if part[key] then part[key] = part[key] == old and amount or math.min(part[key], amount) end
	end
	rows[index] = part
	return part
end

local function batch(name, inputs, product, output, kind)
	local recipe = recipes[name]
	if not recipe then return end
	local ingredients, results
	if inputs then
		ingredients = private(recipe.ingredients)
		for _, spec in ipairs(inputs) do
			if not resize(ingredients, spec[1], spec[2], spec[3]) then return end
		end
	end
	local result
	if product then
		results = private(recipe.results)
		result = resize(results, kind or "item", product, output)
		if not result then return end
	end
	if ingredients then recipe.ingredients = ingredients end
	if results then recipe.results = results end
	return result
end

local function water_batch(name, material, input, water, product, output)
	batch(name, {{"fluid", material, input}, {"fluid", "water", water}}, product, output)
end

-- 4 пластины из рулона: 9 расплава на пластину с водой, 8 с хладагентом.
local function rolls(metals, suffix, fast_suffix, water)
	for _, metal in ipairs(metals) do
		local roll = "angels-roll-" .. metal
		local molten = "angels-liquid-molten-" .. metal
		water_batch(roll .. suffix, molten, 108, water, roll, 3)
		batch(roll .. fast_suffix, {{"fluid", molten, 128}})
	end
end

rolls({ "iron", "copper", "steel", "lead", "tin", "aluminium", "nickel", "silver",
	"zinc", "cobalt", "gold", "titanium", "platinum" }, "", "-2", 60)
rolls({ "brass", "bronze", "nitinol", "invar", "cobalt-steel", "gunmetal" },
	"-casting", "-casting-fast", 15)
-- У вольфрама сохраняем расход газа на рулон и быстрый рецепт.
water_batch("angels-roll-tungsten-casting", "angels-gas-tungsten-hexafluoride", 30, 15,
	"angels-roll-tungsten", 3)

-- В паке по-прежнему пять изделий. За цикл распаковываем два пака.
local function unpack_pair(name, pack, product)
	batch(name, {{"item", pack, 2}}, product, 10)
end

local iron = "angels-iron-gear-wheel-stack"
local steel = "angels-steel-gear-wheel-stack"
local rods = "angels-rod-stack-iron"
water_batch(iron .. "-casting", "angels-liquid-molten-iron", 160, 80, iron, 4)
water_batch(steel .. "-casting", "angels-liquid-molten-steel", 80, 80, steel, 4)
water_batch(rods, "angels-liquid-molten-iron", 160, 80, rods, 4)
batch(steel .. "-casting-fast", {{"fluid", "angels-liquid-molten-steel", 70}})
unpack_pair(iron .. "-converting", iron, "iron-gear-wheel")
unpack_pair(steel .. "-converting", steel, "bob-steel-gear-wheel")
unpack_pair("angels-rod-iron-2", rods, "iron-stick")

-- Две формы стоят 7 песка, из них 5 возвращаются после литья.
batch("ASE-sand-die", {{"item", "angels-solid-sand", 28}})
batch("ASE-iron-gear-casting-expendable", nil, "iron-gear-wheel", 14)
batch("ASE-steel-gear-casting-expendable", nil, "bob-steel-gear-wheel", 13)

if mods["paranoidal-petrochem"] then
	batch("angels-roll-rubber-converting", nil, "bob-rubber", 5)
end
batch("angels-wire-silver-2", nil, "angels-wire-silver", 12)
batch("angels-wire-gold-2", nil, "bob-gilded-copper-cable", 12)
batch("angels-wire-platinum-2", nil, "angels-wire-platinum", 12)

-- Кобальтовый вариант остаётся на 24 единицах смеси.
batch("angels-casting-powder-tungsten-2", nil, "angels-casting-powder-tungsten", 26)
if mods["extendedangels"] then
	batch("angels-casting-powder-tungsten-3", nil, "angels-casting-powder-tungsten", 28)
end

-- Весь возвращённый хладагент исключаем из статистики производства свежего.
local filtration = "angels-coolant-used-filtration-2"
local coolant = batch(filtration, nil, "angels-liquid-coolant", 180, "fluid")
if coolant then
	recipes[filtration].energy_required = 4
	coolant.ignored_by_stats = coolant.amount
end
