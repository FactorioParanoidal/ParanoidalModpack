require("prototypes.assembly-updates")
require("prototypes.assembly-electronics-updates")
require("prototypes.oil-refinery-updates")
require("prototypes.chemical-plant-updates")
require("prototypes.electric-furnace-updates")
require("prototypes.electrolyser-updates")
require("prototypes.chemical-mixing-furnace-updates")
require("prototypes.distillery-updates")
require("prototypes.fluid-furnace-updates")
require("prototypes.centrifuge-updates")

local function fuel(name, value, emissions)
  local fluid = data.raw.fluid[name]
  if not fluid then return end
  fluid.fuel_value = value
  if emissions then fluid.emissions_multiplier = emissions end
end
fuel("crude-oil", "1.9MJ", 10)
fuel("heavy-oil", "1MJ", 3)
fuel("light-oil", "1.5MJ", 2)
fuel("petroleum-gas", "1.2MJ")

if not mods.recycler then return end
local api = bobmods.lib.recipe
-- Refresh only existing forward/reverse pairs. Test each tier separately:
-- optional integrations can supply a single chemical or mixing furnace.
local function series(stem, first, last)
  for tier = first, last do api.update_recycling_recipe_single(stem .. "-" .. tier, true) end
end
series("assembling-machine", 2, 3)
series("bob-assembling-machine", 4, 6)
api.update_recycling_recipe({"centrifuge", "chemical-plant", "oil-refinery"})
api.update_recycling_recipe_single("bob-fluid-furnace", false)
api.update_recycling_recipe({"bob-fluid-mixing-furnace", "bob-fluid-chemical-furnace"})
series("bob-electric-furnace", 2, 3)
api.update_recycling_recipe({"bob-electric-chemical-mixing-furnace", "bob-electric-chemical-mixing-furnace-2"})
series("bob-electronics-machine", 1, 3)
series("bob-centrifuge", 2, 3)
series("bob-chemical-plant", 2, 4)
if data.raw.recipe["bob-distillery-2"] then api.update_recycling_recipe_single("bob-distillery", true) end
series("bob-distillery", 2, 5)
series("bob-electrolyser", 2, 5)
series("bob-oil-refinery", 2, 4)
local convert = settings.startup["bobmods-plates-convert-recipes"]
if convert and convert.value then
  for _, tier in ipairs({"stone", "steel", "electric"}) do
    api.update_recycling_recipe({tier .. "-furnace", "bob-" .. tier .. "-mixing-furnace", "bob-" .. tier .. "-chemical-furnace"})
  end
end
