require("prototypes.recipe.accumulators-updates")
require("prototypes.recipe.boilers-updates")
require("prototypes.recipe.oil-boilers-updates")
require("prototypes.recipe.poles-updates")
require("prototypes.recipe.solar-panels-updates")
require("prototypes.recipe.steam-engines-updates")
require("prototypes.recipe.heat-exchangers-updates")
require("prototypes.recipe.steam-turbines-updates")
require("prototypes.recipe.fluid-generator-updates")
require("prototypes.recipe.nuclear-updates")
require("prototypes.technology.technology-updates")
require("prototypes.burner-reactor-updates")
require("prototypes.heat-pipes-updates")

local function liquid(name, energy, emissions)
  local fluid = data.raw.fluid[name]
  if not fluid then return end
  fluid.fuel_value = energy
  if emissions then fluid.emissions_multiplier = emissions end
end
liquid("crude-oil", "1.9MJ", 10)
liquid("light-oil", "1.5MJ", 2)
liquid("heavy-oil", "1MJ", 3)
liquid("petroleum-gas", "1.2MJ")
for name, emissions in pairs({coal = 2, ["solid-fuel"] = 0.8, ["rocket-fuel"] = 1.2, ["nuclear-fuel"] = 5}) do
  local fuel = data.raw.item[name]
  if fuel then fuel.fuel_emissions_multiplier = emissions end
end

if not mods["recycler"] then return end
-- Each tier is optional. The library only refreshes existing reverse pairs.
local changes = {"accumulator", "nuclear-reactor", "solar-panel"}
local function tiers(stem, first, last)
  for tier = first, last do
    changes[#changes + 1] = "bob-" .. stem .. (tier == 1 and "" or "-" .. tier)
  end
end
tiers("heat-pipe", 2, 4)
for tier = 2, 3 do
  for _, variant in ipairs({"large", "fast", "slow"}) do tiers(variant .. "-accumulator", tier, tier) end
end
-- Preserve the hydrazine recipe's custom icon. A fluid filter describes
-- the fuel box, not which recipes should receive a new recycling icon.
local dedicated
for _, spec in ipairs(require("prototypes.fluid-series")) do
  if spec.name == "bob-hydrazine-generator" then dedicated = spec.name
  else changes[#changes + 1] = spec.name end
end
tiers("burner-reactor", 2, 2)
tiers("fluid-reactor", 1, 2)
tiers("nuclear-reactor", 2, 3)
for _, stem in ipairs({"medium-electric-pole", "big-electric-pole", "substation"}) do tiers(stem, 2, 4) end
if settings.startup["bobmods-power-steam"].value then
  local steam = require("prototypes.steam-series")
  local function changed(names, first)
    for i = first, #names do changes[#changes + 1] = names[i] end
  end
  changed(steam.boilers, 2)
  changed(steam.exchangers, 1)
  changed(steam.oil, 1)
  changed(steam.engines, 2)
  changed(steam.turbines, 1)
end
for tier = 1, 3 do
  tiers("solar-panel-small", tier, tier)
  if tier > 1 then tiers("solar-panel", tier, tier) end
  tiers("solar-panel-large", tier, tier)
end
bobmods.lib.recipe.update_recycling_recipe(changes)
if dedicated then bobmods.lib.recipe.update_recycling_recipe_single(dedicated, false) end
