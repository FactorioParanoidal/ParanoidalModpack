require("paralib")

-- Additions to the existing bill, not replacements. Profiles describe only
-- the tiers present in the port; never infer a price for a new machine.
local basic = "basic-structure-components"
local intermediate = "intermediate-structure-components"
local advanced = "advanced-structure-components"
local otherworld = "anotherworld-structure-components"
local function add(recipe, part, amount)
	if not data.raw.recipe[recipe] then return end
	paralib.bobmods.lib.recipe.add_ingredient(recipe, {type = "item", name = part, amount = amount})
end

-- Only regular series use implicit -2, -3, ... suffixes. A first-tier
-- exception (e.g. Base oil refinery) does not rename its upgrades.
local function series(stem, profile, first)
	for tier, row in ipairs(profile) do
		local name = tier == 1 and (first or stem) or stem .. "-" .. tier
		add(name, row[1], row[2])
	end
end
local processing = {{basic, 1}, {intermediate, 2}, {intermediate, 8}, {advanced, 2}}
local extraction = {{basic, 1}, {intermediate, 2}, {advanced, 2}}
local metallurgy = {{basic, 5}, {intermediate, 5}, {advanced, 5}, {advanced, 10}}

-- Machines. Beta 8 left warehouse-basic alone. The fourth factory extends
-- the existing progression by two tier-3 buildings and advanced components.
for index, part in ipairs({basic, intermediate, advanced}) do
	local name = "factory-" .. (index + 1)
	add(name, part, 50)
	add(name, "factory-" .. index, 2)
end
series("angels-salination-plant", {{intermediate, 5}, {advanced, 5}})
add("angels-washing-plant-2", intermediate, 3)
series("bob-centrifuge", {{intermediate, 3}, {advanced, 3}, {advanced, 10}}, "centrifuge")
add("assembling-machine-3", intermediate, 2)
add("bob-assembling-machine-4", intermediate, 5)
add("bob-assembling-machine-5", advanced, 2)
add("bob-assembling-machine-6", advanced, 10)
add("rocket-silo", "bob-assembling-machine-6", 100)

add("bob-electronics-machine-1", basic, 2)
add("bob-electronics-machine-2", intermediate, 3)
add("bob-electronics-machine-3", advanced, 3)
for tier, part in ipairs({"inserter", "long-handed-inserter", "bob-turbo-inserter"}) do
	add("bob-electronics-machine-" .. tier, part, 4)
end
series("angels-oil-refinery", processing, "oil-refinery")
series("angels-chemical-plant", processing, "chemical-plant")
series("bob-electric-furnace", extraction, "electric-furnace")
series("bob-electric-chemical-mixing-furnace", {{intermediate, 2}, {advanced, 2}})
add("bob-electric-mixing-furnace", "bob-electric-chemical-furnace", 2)
add("bob-electric-mixing-furnace", basic, 2)
add("bob-electric-chemical-furnace", "bob-stone-chemical-furnace", 2)
add("bob-electric-chemical-furnace", basic, 2)

-- Mining: both drills have a fourth tier, the pumpjack list stops at III.
for _, stem in ipairs({"bob-mining-drill", "bob-area-mining-drill"}) do
	series(stem, extraction, stem .. "-1")
	add(stem .. "-4", otherworld, 2)
end
series("bob-pumpjack", extraction, "bob-pumpjack-1")

-- Power. Steam engines II and III get their complete bills in marathon-port.
if data.raw.item["petroleum-generator"] then
	add("petroleum-generator", "bob-steam-engine-3", 1)
	add("petroleum-generator", advanced, 1)
end
if data.raw.item["steam-turbine"] then
	series("bob-steam-turbine", {{advanced, 3}, {advanced, 5}, {otherworld, 1}}, "steam-turbine")
	add("nuclear-reactor", "bob-boiler-4", 1)
	add("nuclear-reactor", advanced, 10)
end
for tier, part in ipairs({basic, intermediate, advanced}) do
	local suffix = tier == 1 and "" or "-" .. tier
	add("bob-solar-panel-small" .. suffix, part, 1)
	add(tier == 1 and "solar-panel" or "bob-solar-panel" .. suffix, part, 2)
	add("bob-solar-panel-large" .. suffix, part, 3)
end

-- Refining
add("angels-thermal-extractor", basic, 1)
add("angels-ore-crusher-2", intermediate, 1)
add("angels-ore-crusher-2", "engine-unit", 2)
add("angels-ore-crusher-3", intermediate, 2)
add("angels-ore-crusher-3", "electric-engine-unit", 2)
add("angels-ore-sorting-facility-2", intermediate, 2)
add("angels-ore-sorting-facility-3", intermediate, 3)
add("angels-ore-sorting-facility-4", advanced, 4)
series("angels-ore-floatation-cell", extraction)
series("angels-ore-leaching-plant", extraction)
series("angels-ore-refinery", {{intermediate, 2}, {advanced, 4}})
series("angels-filtration-unit", {{basic, 4}, {intermediate, 4}})
series("angels-crystallizer", {{basic, 4}, {intermediate, 4}})
series("angels-hydro-plant", {{basic, 2}, {intermediate, 2}, {advanced, 2}})
add("angels-algae-farm-2", basic, 5)
add("angels-algae-farm-3", intermediate, 5)

-- Petrochemistry. Tank numbering is not the order of its component tiers.
series("angels-electrolyser", processing)
series("angels-advanced-chemical-plant", {{intermediate, 3}, {advanced, 3}})
series("angels-gas-refinery-small", processing)
series("angels-gas-refinery", {{basic, 5}, {intermediate, 5}, {intermediate, 10}, {advanced, 5}})
series("angels-separator", processing)
series("angels-steam-cracker", processing)
add("angels-storage-tank-2", basic, 4)
add("angels-storage-tank-1", intermediate, 6)

for _, family in ipairs({"blast-furnace", "induction-furnace", "casting-machine", "ore-processing-machine"}) do
	series("angels-" .. family, metallurgy)
end
series("angels-pellet-press", {metallurgy[1], metallurgy[2], metallurgy[3]})

add("bob-roboport-2", intermediate, 2)
add("bob-roboport-3", advanced, 2)
add("bob-roboport-4", otherworld, 1)
add("bob-power-armor-mk3", "space-science-pack", 100)
add("bob-power-armor-mk4", "planetary-data", 1)
add("bob-power-armor-mk5", "station-science", 1)
