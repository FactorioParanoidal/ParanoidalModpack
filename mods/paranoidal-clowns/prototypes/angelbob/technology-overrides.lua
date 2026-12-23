local OV, CF = angelsmods.functions.OV, clowns.functions

-- The other four unlocks already belong to this technology in data.lua.
-- Do not remove independent effects added before this update.
local grades = require("prototypes.nuclear.grades")
if data.raw.recipe[grades[1].hexafluoride] then
	CF.add_unlock("advanced-uranium-processing-1", grades[1].hexafluoride)
end
--clobber vanilla and angels nuclear fuel recipes
if data.raw.technology["angels-nuclear-fuel"] then
	data.raw.technology["angels-nuclear-fuel"].enabled = false
end
if data.raw.technology["nuclear-fuel"] then
	data.raw.technology["nuclear-fuel"].enabled = false
end
if data.raw.item["angels-thorium-fuel-cell"] then
	OV.disable_recipe("angels-thorium-processing")
end
-- Petrochem has already flushed its OV batch. Move just the known unlocks;
-- other mods may have attached non-recipe effects to this technology.
local kovarex = "kovarex-enrichment-process"
if data.raw.technology[kovarex] then data.raw.technology[kovarex].enabled = false end
CF.add_unlocks("nuclear-fuel-1", {"nuclear-fuel"}, kovarex)
clowns.functions.pre_req_repl("atomic-bomb", "kovarex-enrichment-process", "nuclear-power")
if mods["bobequipment"] then
	clowns.functions.pre_req_repl("bob-fission-reactor-equipment-2", "kovarex-enrichment-process", "mixed-oxide-fuel")
end
if mods["bobvehicleequipment"] then
	clowns.functions.pre_req_repl("bob-vehicle-fission-cell-equipment-3", "kovarex-enrichment-process",
		"mixed-oxide-fuel")
	clowns.functions.pre_req_repl("bob-vehicle-fission-reactor-equipment-3", "kovarex-enrichment-process",
		"mixed-oxide-fuel")
end


for _, tech in ipairs({"mixed-oxide-fuel", "angels-thorium-power", "thorium-nuclear-fuel-reprocessing-2"}) do
	CF.remove_prereq(tech, kovarex)
end
local reprocessing = {
	"angels-advanced-uranium-reprocessing", "angels-plutonium-synthesis", "angels-americium-regeneration",
	"angels-mixed-oxide-cell", "angels-mixed-oxide-reprocessing",
}
CF.add_unlocks("mixed-oxide-fuel", reprocessing, kovarex)
CF.add_unlock("mixed-oxide-fuel", "advanced-nuclear-fuel-reprocessing-b")

clowns.functions.add_prereq("mixed-oxide-fuel", "production-science-pack")
clowns.functions.add_prereq("angels-thorium-power", "thorium-ore-processing")
clowns.functions.add_prereq("angels-thorium-power", "rocket-fuel")
clowns.functions.add_prereq("thorium-nuclear-fuel-reprocessing-2", "angels-thorium-power")
clowns.functions.add_prereq("nuclear-fuel-reprocessing-2", "angels-water-treatment-4")
local function grant_existing(technology, family)
	local available = {}
	for _, recipe in ipairs(family) do
		if data.raw.recipe[recipe] then available[#available + 1] = recipe end
	end
	CF.add_unlocks(technology, available)
end
grant_existing("nuclear-fuel-reprocessing-2", {"radioactive-waste-water-purification", "advanced-nuclear-fuel-reprocessing-2"})
grant_existing("angels-thorium-power", {"clowns-thorium-mixed-oxide", "clowns-thorium-fuel-cell",
	"angels-nuclear-fuel", "angels-nuclear-fuel-2"})
OV.set_science_pack("thorium-nuclear-fuel-reprocessing-2", "utility-science-pack", 1)
-- Match Petrochem's actual machine ladder rather than a setting default.
local function tier(id)
	local tech, recipe = data.raw.technology[id], data.raw.recipe[id]
	if not (mods.bobassembly and tech and tech.enabled ~= false and not tech.hidden
		and data.raw["assembling-machine"][id] and recipe and not recipe.hidden) then return end
	if recipe.enabled ~= false then return id end
	for _, effect in ipairs(tech.effects or {}) do
		if effect.type == "unlock-recipe" and effect.recipe == id then return id end
	end
end
local bob_tiers = tier("bob-centrifuge-2")
if bob_tiers then clowns.functions.add_prereq("mixed-oxide-fuel", "bob-centrifuge-2") end
if data.raw.technology["bobingabout-enrichment-process"] then
	OV.remove_prereq("bobingabout-enrichment-process", "kovarex-enrichment-process")
	clowns.functions.pre_req_repl("thorium-nuclear-fuel-reprocessing-2", "bobingabout-enrichment-process",
		"nuclear-fuel-reprocessing-2")
end
local first = bob_tiers or "nuclear-power"
local second = bob_tiers and tier("bob-centrifuge-3") or first
local lower = {"depleted-uranium-reprocessing"}
local upper = second == first and lower or {}
local batches = {lower, upper}
for _, grade in ipairs(grades) do
	local recipes = batches[grade.centrifuge]
	if recipes then recipes[#recipes + 1] = grade.recipe end
end
grant_existing(first, lower)
if second ~= first then grant_existing(second, upper) end
CF.add_prereq("angels-thorium-power", first)
CF.add_prereq("nuclear-fuel-1", first)
