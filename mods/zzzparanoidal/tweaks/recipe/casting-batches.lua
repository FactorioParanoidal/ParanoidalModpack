-- Баланс партий после правок Beta 8, до пересборки рецептов переработки.
local recipes = data.raw.recipe

local function amount(entries, name, value)
	for _, entry in ipairs(entries) do
		if entry.name == name then
			entry.amount = value
			return entry
		end
	end
	error("Missing casting batch component: " .. name)
end

local function water_batch(recipe, material, input, water, product, output)
	amount(recipe.ingredients, material, input)
	amount(recipe.ingredients, "water", water)
	amount(recipe.results, product, output)
end

-- 4 пластины из рулона: 9 расплава на пластину с водой, 8 с хладагентом.
local function rolls(metals, suffix, fast_suffix, water)
	for _, metal in ipairs(metals) do
		local roll = "angels-roll-" .. metal
		local molten = "angels-liquid-molten-" .. metal
		water_batch(recipes[roll .. suffix], molten, 108, water, roll, 3)
		amount(recipes[roll .. fast_suffix].ingredients, molten, 128)
	end
end

rolls({ "iron", "copper", "steel", "lead", "tin", "aluminium", "nickel", "silver",
	"zinc", "cobalt", "gold", "titanium", "platinum" }, "", "-2", 60)
rolls({ "brass", "bronze", "nitinol", "invar", "cobalt-steel", "gunmetal" },
	"-casting", "-casting-fast", 15)
-- У вольфрама сохраняем расход газа на рулон и быстрый рецепт.
water_batch(recipes["angels-roll-tungsten-casting"], "angels-gas-tungsten-hexafluoride", 30, 15,
	"angels-roll-tungsten", 3)

-- В паке по-прежнему пять изделий. За цикл распаковываем два пака.
local function unpack_pair(recipe, pack, product)
	amount(recipe.ingredients, pack, 2)
	amount(recipe.results, product, 10)
end

local iron = "angels-iron-gear-wheel-stack"
local steel = "angels-steel-gear-wheel-stack"
local rods = "angels-rod-stack-iron"
water_batch(recipes[iron .. "-casting"], "angels-liquid-molten-iron", 160, 80, iron, 4)
water_batch(recipes[steel .. "-casting"], "angels-liquid-molten-steel", 80, 80, steel, 4)
water_batch(recipes[rods], "angels-liquid-molten-iron", 160, 80, rods, 4)
amount(recipes[steel .. "-casting-fast"].ingredients, "angels-liquid-molten-steel", 70)
unpack_pair(recipes[iron .. "-converting"], iron, "iron-gear-wheel")
unpack_pair(recipes[steel .. "-converting"], steel, "bob-steel-gear-wheel")
unpack_pair(recipes["angels-rod-iron-2"], rods, "iron-stick")

-- Две формы стоят 7 песка, из них 5 возвращаются после литья.
amount(recipes["ASE-sand-die"].ingredients, "angels-solid-sand", 28)
amount(recipes["ASE-iron-gear-casting-expendable"].results, "iron-gear-wheel", 12)
amount(recipes["ASE-steel-gear-casting-expendable"].results, "bob-steel-gear-wheel", 12)

if mods["paranoidal-petrochem"] then
	amount(recipes["angels-roll-rubber-converting"].results, "bob-rubber", 5)
end
amount(recipes["angels-wire-silver-2"].results, "angels-wire-silver", 12)
amount(recipes["angels-wire-gold-2"].results, "bob-gilded-copper-cable", 12)
amount(recipes["angels-wire-platinum-2"].results, "angels-wire-platinum", 12)

-- Кобальтовый вариант остаётся на 24 единицах смеси.
amount(recipes["angels-casting-powder-tungsten-2"].results, "angels-casting-powder-tungsten", 26)
if mods["extendedangels"] then
	amount(recipes["angels-casting-powder-tungsten-3"].results, "angels-casting-powder-tungsten", 28)
end

-- Весь возвращённый хладагент исключаем из статистики производства свежего.
local filtration = recipes["angels-coolant-used-filtration-2"]
filtration.energy_required = 4
local coolant = amount(filtration.results, "angels-liquid-coolant", 180)
coolant.ignored_by_stats = coolant.amount
