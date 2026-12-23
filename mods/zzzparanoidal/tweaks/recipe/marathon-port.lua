-- Final 1.1 prices after marathon, bobpower, Angels OV and KaoExtended.
-- Full bills and adjustments to a single input have different semantics.
require("__zzzparanoidal__.paralib")
local recipes, api = data.raw.recipe, bobmods.lib.recipe
local function item(name, amount) return {type = "item", name = name, amount = amount} end
local function bill(name, ingredients, seconds)
	local recipe = recipes[name]
	if not recipe or not paralib.bobmods.lib.recipe.set_ingredients(name, ingredients) then return end
	if seconds then recipe.energy_required = seconds end
	return recipe
end
local function adjust(name, part, amount, seconds)
	local recipe = recipes[name]
	if recipe and api.set_ingredient(name, item(part, amount)) and seconds then recipe.energy_required = seconds end
end
local function time(name, seconds)
	if recipes[name] then recipes[name].energy_required = seconds end
end

-- Ammo and armor. Keep foreign additions to light armor (e.g. a respirator).
bill("firearm-magazine", {item("iron-plate", 5)}, 2)
bill("rocket", {item("electronic-circuit", 1), item("explosives", 2), item("angels-rocket-booster", 1)}, 8)
adjust("light-armor", "iron-plate", 100, 5)
bill("heavy-armor", {item("copper-plate", 500), item("steel-plate", 50), item("light-armor", 1)}, 10)

-- Ordinary pipe price, then pipe and plate quantities per underground pair.
for _, row in ipairs({
	{"copper", "copper-plate", 4, 10, 15},
	{"steel", "steel-plate", 4, 15, 15},
	{"plastic", "plastic-bar", 4, 100, 200},
	{"bronze", "bob-bronze-alloy", 4, 15, 15},
	{"brass", "bob-brass-alloy", 4, 20, 15},
	{"ceramic", "bob-silicon-nitride", 4, 25, 15},
	{"titanium", "bob-titanium-plate", 4, 25, 10},
	{"tungsten", "tungsten-plate", 2, 25, 10},
	{"copper-tungsten", "bob-copper-tungsten-alloy", 2, 250, 100},
}) do
	local pipe = "bob-" .. row[1] .. "-pipe"
	adjust(pipe, row[2], row[3])
	bill(pipe .. "-to-ground", {item(pipe, row[4]), item(row[2], row[5])})
end
bill("bob-small-inline-storage-tank", {item("iron-plate", 25), item("pipe", 4)})
for index, row in ipairs({
	{"pump", "bob-aluminium-plate", "bob-bronze-pipe"},
	{"bob-pump-2", "bob-titanium-plate", "bob-brass-pipe"},
	{"bob-pump-3", "bob-nitinol-alloy", "bob-copper-tungsten-pipe"},
}) do
	bill("bob-pump-" .. (index + 1), {item(row[1], 2), item(row[2], 10), item(row[3], 6)}, 5)
end

-- Steam engines. Angels downgrades the third tier's cobalt-steel gear and bearing.
bill("bob-steam-engine-2", {
	item("steel-plate", 75), item("bob-steel-pipe", 25), item("bob-steel-gear-wheel", 25),
	item("bob-steel-bearing", 20), item("basic-structure-components", 1), item("steam-engine", 2),
}, 50)
bill("bob-steam-engine-3", {
	item("bob-brass-pipe", 25), item("bob-brass-alloy", 45), item("bob-brass-gear-wheel", 25),
	item("bob-steel-bearing", 20), item("intermediate-structure-components", 1), item("bob-steam-engine-2", 2),
}, 40)
bill("bob-steam-engine-4", {
	item("bob-titanium-pipe", 25), item("bob-titanium-plate", 40), item("bob-titanium-gear-wheel", 25),
	item("bob-titanium-bearing", 25), item("bob-steam-engine-3", 2),
}, 30)
bill("bob-steam-engine-5", {
	item("bob-copper-tungsten-pipe", 25), item("bob-nitinol-alloy", 40), item("bob-nitinol-gear-wheel", 25),
	item("bob-nitinol-bearing", 25), item("bob-steam-engine-4", 2),
}, 20)

-- Circuits and intermediates
adjust("copper-cable", "copper-plate", 5, 2)
local function etchant(amount)
	return {type = "fluid", name = "angels-liquid-ferric-chloride-solution", amount = amount}
end
bill("bob-circuit-board", {
	item("bob-phenolic-board", 2), item("copper-plate", 4), etchant(10), item("bob-tin-plate", 3),
})
bill("bob-superior-circuit-board", {
	item("bob-fibreglass-board", 2), item("copper-plate", 5), etchant(15), item("bob-silver-plate", 1),
})
time("iron-gear-wheel", 1.5)
bill("low-density-structure", {
	item("plastic-bar", 15), item("bob-titanium-plate", 15), item("bob-aluminium-plate", 30),
}, 45)

-- Logistics
adjust("iron-chest", "iron-plate", 20)
bill("steel-chest", {item("steel-plate", 32), item("iron-chest", 2)})
bill("bob-brass-chest", {item("bob-brass-alloy", 16), item("steel-chest", 2)})
bill("bob-titanium-chest", {item("bob-titanium-plate", 16), item("bob-brass-chest", 2)})
adjust("wooden-chest", "wood", 16)
adjust("pipe", "iron-plate", 4)
bill("pipe-to-ground", {item("pipe", 10), item("iron-plate", 10)})
bill("rail", {item("iron-stick", 2), item("steel-plate", 2), item("angels-stone-crushed", 10), item("concrete", 6)})
bill("small-lamp", {item("iron-stick", 4), item("iron-plate", 2), item("bob-basic-circuit-board", 2)})
bill("gun-turret", {
	item("iron-plate", 25), item("bob-basic-circuit-board", 8), item("iron-gear-wheel", 16), item("motor", 4),
}, 10)
bill("landfill", {item("stone", 200)}, 2)

-- Production and science
bill("electric-mining-drill", {
	item("iron-plate", 100), item("iron-gear-wheel", 10), item("electric-motor", 4),
	item("burner-mining-drill", 1), item("mining-drill-bit-mk1", 1),
}, 10)
bill("steel-furnace", {item("steel-plate", 25), item("stone-brick", 10), item("stone-furnace", 2)}, 10)
time("assembling-machine-1", 5)
bill("assembling-machine-2", {
	item("electronic-circuit", 25), item("assembling-machine-1", 2), item("electric-motor", 4),
	item("basic-structure-components", 1),
}, 10)
bill("boiler", {item("iron-plate", 20), item("stone-furnace", 2), item("pipe", 15)})
time("steam-engine", 60)
bill("accumulator", {item("iron-plate", 10), item("battery", 10), item("electronic-circuit", 3)}, 20)
bill("lab", {item("electronic-circuit", 25), item("electric-motor", 10), item("burner-lab", 2)}, 20)
time("automation-science-pack", 10)
time("logistic-science-pack", 15)

-- Weapons
bill("pistol", {item("copper-plate", 25), item("iron-plate", 25)}, 1)
bill("submachine-gun", {item("iron-gear-wheel", 25), item("copper-plate", 25), item("iron-plate", 25)}, 3)
bill("shotgun", {item("iron-plate", 25), item("iron-gear-wheel", 10), item("copper-plate", 50), item("wood", 5)}, 4)
bill("combat-shotgun", {item("steel-plate", 15), item("iron-gear-wheel", 10), item("copper-plate", 50), item("wood", 10)}, 8)

-- AAI's alternate recipe takes over only if it exists and the complete
-- replacement succeeded. Keep the Base ID for the tutorial and Tight Spot.
local wood = recipes["electronic-circuit-wood"]
if wood and not wood.hidden and data.raw.technology.electronics and bill(wood.name, {
	item("bob-basic-electronic-components", 16), item("bob-basic-circuit-board", 1),
	item("copper-cable", 4), item("bob-solder", 1),
}, 6) then
	wood.icons = nil
	wood.icon = "__bobelectronics__/graphics/icons/basic-electronic-circuit-board.png"
	wood.icon_size, wood.order = 64, "y[vanilla]-a"
	if recipes["electronic-circuit"] then api.hide("electronic-circuit") end
	if recipes["stone-tablet"] then api.hide("stone-tablet") end
	if data.raw.item["stone-tablet"] then bobmods.lib.item.hide("stone-tablet") end
end
