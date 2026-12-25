if not bobmods then
  bobmods = {}
end
if not bobmods.plates then
  bobmods.plates = {}
end

local ores = bobmods.ores
local function enable(key)
  local ore = ores[key]
  local resource = ore and data.raw.resource[ore.name]
  if not (resource and ore.create_autoplace) then return end
  -- A startup selection may have registered the same Core placement already.
  -- Do not overwrite that placement (or a patch applied since registration).
  if not (ore.enabled and resource.autoplace) then ore.create_autoplace() end
end
for _, key in ipairs({"bauxite", "gold", "lead", "quartz", "rutile", "silver", "tin", "tungsten", "zinc"}) do enable(key) end
if ores.settings and ores.settings.LeadGivesNickel == false then enable("nickel") end
if ores.settings and ores.settings.GemsFromOtherOres == false then enable("gems") end
if not settings.startup["bobmods-plates-groundwater"].value then
  enable("water")
  if not mods["space-age"] then enable("lithia_water") end
end
enable("thorium")

require("prototypes.category")

require("prototypes.distillery")

require("prototypes.item.gems")
require("prototypes.item.chemicals")
require("prototypes.item.resource")
require("prototypes.item.plates")
require("prototypes.item.alloys")
require("prototypes.item.parts")
require("prototypes.item.electronics")
require("prototypes.item.entities")
require("prototypes.item.nuclear")

require("prototypes.entity.entities")
require("prototypes.entity.pumps")
require("prototypes.entity.nuclear")

require("prototypes.recipe.gems-recipe")
require("prototypes.recipe.chemistry-recipe")
require("prototypes.recipe.resource-recipe")
require("prototypes.recipe.plates-recipe")
require("prototypes.recipe.alloy-recipe")
require("prototypes.recipe.parts-recipe")
require("prototypes.recipe.electronics-recipe")
require("prototypes.recipe.entity-recipe")
require("prototypes.recipe.void-recipe")
require("prototypes.recipe.nuclear-recipe")

require("prototypes.technology")
require("prototypes.technology-metal")
require("prototypes.technology-nuclear")

require("prototypes.item.alien")
require("prototypes.recipe.alien-recipe")
require("prototypes.technology-alien")

require("prototypes.tips-and-tricks")

if feature_flags["quality"] then
  for _, name in ipairs({"bob-electrolyser", "bob-electric-chemical-furnace", "bob-electric-mixing-furnace"}) do
    bobmods.lib.machine.allow_quality(data.raw["assembling-machine"][name])
  end
end
