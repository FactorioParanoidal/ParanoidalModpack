-- Legacy KaoExtended prices. This pass precedes bi2-fixes, marathon-port and OV.execute.
require("__zzzparanoidal__.paralib")
local recipe = paralib.bobmods.lib.recipe
local private = require("__boblibrary__/private-list")
local function item(name, amount)
	return {type = "item", name = name, amount = amount}
end

-- These upgrades removed *all* rows with the old name (including fluids), then
-- appended one plain item. set_ingredient would retain the slot and metadata.
-- For a known item and a fixed count of 2 or 4, Bob's second copy and search
-- cannot find another match. Keep the two original calls on incomplete inputs:
-- the removal still takes effect if the addition fails, with Bob's diagnostics.
local function predecessor(name, previous, amount)
	local prototype = data.raw.recipe[name]
	local row = item(previous, amount or 2)
	if not (prototype and data.raw.item[previous]) then
		recipe.remove_ingredient(name, previous)
		recipe.add_new_ingredient(name, row)
		return
	end
	local inputs = private(prototype.ingredients)
	if prototype.ingredients then bobmods.lib.item.remove(inputs, previous) end
	inputs[#inputs + 1] = row
	prototype.ingredients = inputs
end

local function chain(prefix, last, previous, first)
	previous = previous or prefix
	for tier = first or 2, last do
		local name = prefix .. "-" .. tier
		predecessor(name, previous)
		previous = name
	end
end

-- Robot removals all precede the additions. Unlike the chains below, this is add, not add_new.
local function robots(edit)
	local logistic, construction = "logistic-robot", "construction-robot"
	for tier = 2, 4 do
		local next_logistic, next_construction = "bob-logistic-robot-" .. tier, "bob-construction-robot-" .. tier
		edit(next_logistic, logistic)
		edit(next_construction, construction)
		logistic, construction = next_logistic, next_construction
	end
end
robots(recipe.remove_ingredient)
robots(function(name, previous) recipe.add_ingredient(name, item(previous, 2)) end)

chain("bob-radar", 5, "radar")
predecessor("storage-tank", "bob-small-inline-storage-tank", 4)
chain("bob-storage-tank", 4, "storage-tank")
predecessor("bob-storage-tank-all-corners", "bob-small-storage-tank", 4)
chain("bob-storage-tank-all-corners", 4)
predecessor("angels-storage-tank-3", "bob-small-inline-storage-tank", 4)
predecessor("angels-storage-tank-2", "angels-storage-tank-3", 4)

-- Steam engines 2–5 and the full assembling-machine-2 bill belong to marathon-port.
chain("bob-boiler", 5, "boiler")
predecessor("steam-turbine", "bob-steam-engine-3")
chain("bob-steam-turbine", 3, "steam-turbine")
predecessor("assembling-machine-3", "assembling-machine-2")
chain("bob-assembling-machine", 6, "assembling-machine-3", 4)
-- batch01-blue-beta8 owns the first electronics machine. Keep Bob's original
-- gears as a fallback if that complete replacement cannot be installed.
chain("bob-electronics-machine", 3, "bob-electronics-machine-1")
chain("bob-nuclear-reactor", 3, "nuclear-reactor")
chain("angels-oil-refinery", 4, "oil-refinery")

-- These four families retain their actual item slots. A disabled family or
-- missing tier must not donate the preceding survivor to the next tier.
local function ladder(previous, prefix, first, last)
	for tier = first, last do
		local name = prefix .. tier
		if data.raw.recipe[name] and data.raw.item[previous] then
			bobmods.lib.recipe.set_ingredient(name, item(previous, 2))
		end
		previous = name
	end
end
ladder("pumpjack", "bob-pumpjack-", 1, 3)
ladder("electric-furnace", "bob-electric-furnace-", 2, 3)
ladder("electric-mining-drill", "bob-mining-drill-", 1, 4)
ladder("electric-mining-drill", "bob-area-mining-drill-", 1, 4)

recipe.add_new_ingredient("bob-plasma-turret-1", item("laser-turret", 4))
for tier = 2, 4 do
	local name = "bob-plasma-turret-" .. tier
	predecessor(name, "bob-plasma-turret-" .. (tier - 1))
	recipe.add_new_ingredient(name, item("bob-laser-turret-" .. tier, 2))
end
chain("bob-laser-turret", 5, "laser-turret")

-- Only the Angel's input is optional. Bob's Mk 3 still takes the matching Mk 2.
for _, role in ipairs({"passive-provider", "active-provider", "buffer", "requester", "storage"}) do
	local angels_chest = "angels-logistic-chest-" .. role
	local prefix = "bob-" .. role .. "-chest-"
	local mk2 = prefix .. "2"
	if bobmods.lib.item.exists("item", angels_chest) then
		recipe.add_new_ingredient(mk2, item(angels_chest, 1))
	end
	recipe.add_new_ingredient(prefix .. "3", item(mk2, 1))
end

-- Angel's. Extra tiers are guarded by the target item, not the recipe or previous item.
local function optional(prefix, tier)
	local name = prefix .. "-" .. tier
	if data.raw.item[name] then predecessor(name, prefix .. "-" .. (tier - 1)) end
end
chain("angels-liquifier", 4)
chain("angels-ore-crusher", 3)
optional("angels-ore-crusher", 4)
chain("angels-ore-sorting-facility", 4)
chain("angels-ore-floatation-cell", 3)
optional("angels-ore-floatation-cell", 4)
chain("angels-ore-leaching-plant", 3)
chain("angels-ore-refinery", 2)
optional("angels-ore-refinery", 3)
chain("angels-filtration-unit", 2)
optional("angels-filtration-unit", 3)
chain("angels-crystallizer", 2)
optional("angels-crystallizer", 3)
chain("angels-algae-farm", 3)
chain("angels-hydro-plant", 3)
chain("angels-salination-plant", 2)
chain("angels-washing-plant", 2)
optional("angels-washing-plant", 3)
optional("angels-washing-plant", 4)
chain("angels-electric-boiler", 3)
-- Keep the Mk 2 cost from Angel's recipe builder. Only Mk 3 overrides the predecessor count.
predecessor("angels-powderizer-3", "angels-powderizer-2")
chain("angels-electro-whinning-cell", 2)
chain("angels-ore-processing-machine", 4)
chain("angels-pellet-press", 4)
chain("angels-powder-mixer", 4)
chain("angels-blast-furnace", 4)
chain("angels-chemical-furnace", 4)
chain("angels-induction-furnace", 4)
chain("angels-casting-machine", 4)
chain("angels-strand-casting-machine", 4)
-- МНЛЗ: каркасы как у остальных металлургических машин (решение пользователя 2026-10-29).
for tier, frame in ipairs({"basic", "intermediate", "advanced", "advanced"}) do
	local name = tier == 1 and "angels-strand-casting-machine" or "angels-strand-casting-machine-" .. tier
	recipe.add_new_ingredient(name, item(frame .. "-structure-components", 5))
end
predecessor("angels-sintering-oven-5", "angels-sintering-oven-4")
chain("angels-electrolyser", 4)
chain("angels-air-filter", 2)
chain("angels-separator", 4)
chain("angels-gas-refinery-small", 4)
chain("angels-gas-refinery", 4)
chain("angels-steam-cracker", 4)
chain("angels-advanced-chemical-plant", 2)
chain("angels-chemical-plant", 4, "chemical-plant")
chain("clowns-sluicer", 2)

paralib.bobmods.lib.recipe.add_new_ingredient("memory-unit", { type = "item", name = "warehouse-basic", amount = 2 })
paralib.bobmods.lib.recipe.add_new_ingredient(
	"fluid-memory-unit",
	{ type = "item", name = "angels-storage-tank-1", amount = 2 }
)
-- Как в Beta 8 (fluid-memory-storage 1.4.6): четыре энергощита; версия мода для 2.0 даёт два.
paralib.bobmods.lib.recipe.set_ingredient(
	"fluid-memory-unit",
	{ type = "item", name = "energy-shield-equipment", amount = 4 }
)
paralib.bobmods.lib.tech.add_prerequisite("fluid-memory-storage", "angels-metallurgy-2") -- газовый резервуар открывается в Металлургии 2

recipe.add_new_ingredient("accumulator", item("electronic-circuit", 4))
recipe.add_new_ingredient("modular-armor", item("heavy-armor", 1))

-- Only the coloured recipes move; the uncoloured item moves with the coloured items.
local artifact = "bob-alien-artifact"
local coloured = {}
for i, colour in ipairs({"red", "orange", "yellow", "green", "blue", "purple"}) do
	coloured[i] = artifact .. "-" .. colour
	recipe.enabled(coloured[i], false)
end
recipe.enabled(artifact, false)
for _, name in ipairs(coloured) do recipe.enabled(name .. "-from-small", false) end
local function place(group, include_base)
	if include_base then group[artifact].group = "bio-processing-alien" end
	for _, name in ipairs(coloured) do group[name].group = "bio-processing-alien" end
	if include_base then group[artifact].subgroup = "angels-bio-processing-alien-large" end
	for _, name in ipairs(coloured) do group[name].subgroup = "angels-bio-processing-alien-large" end
end
place(data.raw.recipe, false)
place(data.raw.item, true)

recipe.add_ingredient("bi-bio-accumulator", item("accumulator", 30))
recipe.set_ingredients("bob-tungsten-carbide-x", {item("angels-solid-carbon", 8), item("bob-tungsten-oxide", 12)})

-- Complete bills come later than the predecessor changes. If a part is unavailable,
-- Bob rejects the full bill and the preceding change must still be in effect.
local materials = {
	{"iron-plate", "bob-basic-circuit-board", "pipe", "stone-brick", "iron-gear-wheel"},
	{"bob-bronze-alloy", "electronic-circuit", "bob-bronze-pipe", "angels-clay-brick", "bob-steel-gear-wheel"},
	{"bob-aluminium-plate", "advanced-circuit", "bob-brass-pipe", "concrete", "bob-brass-gear-wheel"},
	{"bob-titanium-plate", "processing-unit", "bob-titanium-pipe", "refined-concrete", "bob-titanium-gear-wheel"},
}
local function processing(base, prefix, chemical)
	local previous
	for tier, parts in ipairs(materials) do
		local name = tier == 1 and base or prefix .. tier
		local inputs = {item(parts[1], 40), item(parts[2], 3), item(parts[3], 40),
			chemical and item(parts[5], 25) or item(parts[4], 60)}
		if previous then inputs[5] = item(previous, 2) end
		recipe.set_ingredients(name, inputs)
		previous = name
	end
end
processing("angels-liquifier", "angels-liquifier-", false)
recipe.set_ingredients("angels-thermal-extractor", {
	item("bob-aluminium-plate", 24), item("advanced-circuit", 5), item("bob-brass-pipe", 12),
	item("concrete", 20), item("bob-brass-gear-wheel", 12), item("intermediate-structure-components", 5),
})
processing("chemical-plant", "angels-chemical-plant-", true)

-- Исправление цены бойлеров (SEO). The previous boiler belongs in slot two.
local boiler = "boiler"
for i, parts in ipairs({
	{"bob-steel-pipe", "steel-plate"}, {"bob-brass-pipe", "bob-invar-alloy"},
	{"bob-titanium-pipe", "tungsten-plate"}, {"bob-copper-tungsten-pipe", "bob-copper-tungsten-alloy"},
}) do
	local next_boiler = "bob-boiler-" .. (i + 1)
	recipe.set_ingredients(next_boiler, {item(parts[1], 15), item(boiler, 2), item(parts[2], 20)})
	boiler = next_boiler
end

recipe.set_ingredients("inserter", {
	item("electric-motor", 2), item("burner-inserter", 1), item("bob-basic-circuit-board", 4),
})
recipe.set_ingredients("angels-crystal-powder-slurry", {
	item("angels-crystal-powder", 10), {type = "fluid", name = "angels-water-purified", amount = 10},
})
recipe.set_result("angels-crystal-powder-slurry", {name = "angels-crystal-slurry", type = "fluid", amount = 10})
bobmods.lib.recipe.set_category("angels-solid-trinitrotoluene", "angels-advanced-chemistry") -- Factorio 2.1: categories[1]

-- За открытие голографического знака отвечает tweaks.recipe.holographic-signs-port.
-- Печи для сплавов: вшиваем базовую печь как в 1.1 (Oberhaul beltrecipes.lua:154-173).
recipe.set_ingredients("bob-stone-mixing-furnace", {item("stone-furnace", 1), item("stone-brick", 5)})
recipe.set_ingredients("bob-steel-mixing-furnace", {
	item("steel-furnace", 1), item("steel-plate", 10), item("stone-brick", 10),
})
-- electric-mixing: chemical-furnace (от insert-structured-components) → electric-furnace (1.1).
recipe.remove_ingredient("bob-electric-mixing-furnace", "bob-electric-chemical-furnace")
recipe.add_ingredient("bob-electric-mixing-furnace", item("electric-furnace", 1))
-- electric-chemical-mixing: electric-furnace → electric-mixing-furnace (1.1).
recipe.replace_ingredient("bob-electric-chemical-mixing-furnace", "electric-furnace", "bob-electric-mixing-furnace")

-- User exception: iron-stick opens through the existing burner-mechanics technology.
recipe.enabled("iron-stick", false)
recipe.set_ingredients("bob-basic-circuit-board", {item("condensator", 2), item("bob-wooden-board", 1), item("copper-cable", 3)})
recipe.replace_ingredient("bi-bio-farm", "stone-crushed", "stone-brick")

-- aai-industry ввёл айтем sand и завязал на него concrete (5 stone-brick + 10 sand + 2 iron-stick + 100 water).
-- Vanilla sand производится только из bob-quartz (через angels-ore-sorting-2/3/4 — поздняя цепочка),
-- а angels-цепочка делает angels-solid-sand и concrete её не принимает. Из-за этого блокируется ранний rail.
-- Для бетона замена нужна уже здесь. Сам песок выводит sand-merge только
-- после проверки всех потребителей: при несовместимых входах он ещё нужен.
if data.raw.recipe["concrete"] and data.raw.item["angels-solid-sand"] then
	recipe.replace_ingredient("concrete", "sand", "angels-solid-sand")
end
