-- The whole technology update runs before the next mod. Gather transfers in
-- their original order and visit the previous recipe owners just once.
local util = require("data-util")
local tech, recipes = data.raw.technology, data.raw.recipe
local add, remove = util.tech_add_prerequisites, util.tech_remove_prerequisites
local groups = {}
local function lock(owner, list)
  groups[#groups + 1] = {owner, list}
end
local function prerequisite_for(parent, children)
  for _, name in ipairs(children) do add(name, parent) end
end

add("programmable-structures", "radar")
add("nuclear-power", "steam-power")
add("uranium-mining", "electric-mining-drill")
add("electric-mining-drill", "electricity")
prerequisite_for("electronics", {"fast-inserter", "radar", "gate", "circuit-network", "automation-2",
  "logistics-2", "solar-energy", "advanced-circuit"})
add("modules", "electric-lab")
add("oil-processing", {"glass-processing", "automation"})
add("steel", "basic-fluid-handling")
add("coal-liquefaction", "steam-power")
add("solar-energy", "glass-processing")
add("advanced-material-processing-2", "concrete")
add("concrete", {"automation-2", "sand-processing"})
remove("automation-2", "speed-module")
add("automation-3", {"automation-2", "electric-engine", "concrete"})
add("chemical-science-pack", "engine")

lock("burner-mechanics", {"motor", "iron-stick", "burner-inserter", "burner-mining-drill", "burner-assembling-machine", "burner-lab"})
lock("basic-logistics", "transport-belt")
lock("logistics", {"underground-belt", "splitter"})
lock("electricity", "copper-cable")
lock("medium-electric-pole", "medium-electric-pole")
if tech.concrete and tech["medium-electric-pole"] then
  remove("electric-energy-distribution-1", {"logistic-science-pack", "steel-processing"})
  add("electric-energy-distribution-1", {"concrete", "medium-electric-pole"})
end

-- Some older integrations use unprefixed IDs. Do not equate these with
-- current Bob recipes: Bob's own AAI integration sets the upgrade bills.
add("radars", "radar")
prerequisite_for("basic-fluid-handling", {"water-bore-1", "water-miner-1", "air-compressor-1", "electrolysis-1",
  "alloy-processing-1", "bob-greenhouse", "chemical-processing-1", "bob-pumpjacks-1"})
prerequisite_for("electric-mining-drill", {"bob-drills-1", "bob-area-drills-1"})
add(tech["bob-boiler-1"] and "bob-boiler-1" or "bob-boiler-2", "steam-power")
add("gas-canisters", "fluid-handling")
prerequisite_for("steam-power", {"steam-engine-generator-1", "bob-steam-engine-2", "bob-steam-power-1", "bob-oil-boiler-1"})
util.tech_set_count("bob-steam-power-1", 100)

local basic = tech["basic-logistics"]
local function name_belt_tiers(second)
  basic.localised_name = {"technology-name.basic-logistics-1"}
  second.localised_name = {"technology-name.basic-logistics-2"}
end
if basic and tech["logistics-0"] then
  name_belt_tiers(tech["logistics-0"])
  remove("logistic-science-pack", "basic-logistics")
  add("logistic-science-pack", "logistics-0")
  add("logistics-0", "basic-logistics")
  if recipes["basic-transport-belt"] then
    lock("basic-logistics", "basic-transport-belt")
    lock("logistics", "transport-belt")
  end
end
if basic and tech["bob-logistics-0"] and tech.logistics and recipes["basic-transport-belt"] then
  name_belt_tiers(tech["bob-logistics-0"])
  tech["bob-logistics-0"].prerequisites = {"basic-logistics"}
  util.tech_set_count("bob-logistics-0", 20)
  lock("basic-logistics", "basic-transport-belt")
  tech.logistics.prerequisites = {"bob-logistics-0"}
  util.tech_set_count("logistics", 100)
  lock("logistics", "transport-belt")
end

prerequisite_for("electricity", {"ore-crushing", "gardens", "angels-metallurgy-1"})
prerequisite_for("basic-fluid-handling", {"basic-chemistry", "angels-fluid-control", "bio-processing-green",
  "bio-processing-brown", "water-treatment", "oil-gas-extraction", "slag-processing-1"})
add("angels-glass-smelting-1", "glass-processing")
if data.raw.item["solid-sand"] then lock("water-washing-1", "sand-to-solid-sand") end
lock("sand-processing", "sand")
lock("glass-processing", {"glass", "quartz-glass"})
lock("fuel-processing", "fuel-processor")
lock("automation", "inserter")
lock("electricity", {"electric-motor", "burner-turbine", "inserter", "small-electric-pole", "small-iron-electric-pole", "kr-wind-turbine"})
util.tech_set_count("kr-automation-core", 10)
if recipes["basic-circuit-board"] then
  lock("electronics", {"wooden-board", "basic-circuit-board"})
else
  lock("electronics", {"stone-tablet", "electronic-circuit", "electronic-circuit-wood"})
end

lock("basic-fluid-handling", {"pipe", "pipe-to-ground", "copper-pipe", "copper-pipe-to-ground", "stone-pipe",
  "stone-pipe-to-ground", "offshore-pump", "bob-valve"})
lock("fluid-handling", "pump")
lock("steam-power", "steam-engine")
-- This exception is for legacy Petrochem's earlier basic-chemistry only.
-- If it does not exist, leave the original boiler unlocks alone.
lock(mods["angelspetrochem"] and "basic-chemistry" or "steam-power", "boiler")
lock("electric-lab", "lab")
lock("concrete-walls", "concrete-wall")
lock("steel-walls", "steel-wall")
lock("concrete-gates", "concrete-gate")
lock("steel-gates", "steel-gate")
lock("circuit-network", "pushbutton")
util.lock_recipe_groups(groups)

for name, sprite in pairs({electricity = "electricity", ["electric-engine"] = "electric-engine", engine = "multi-cylinder-engine"}) do
  local technology = tech[name]
  if technology and not technology.icons then
    technology.icon = "__aai-industry__/graphics/technology/" .. sprite .. ".png"
    technology.icon_size = 256
  end
end
