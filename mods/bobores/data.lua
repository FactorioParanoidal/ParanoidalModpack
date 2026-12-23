if not bobmods then
  bobmods = {}
end
if not bobmods.ores then
  bobmods.ores = {}
end
if not bobmods.gems then
  bobmods.gems = {}
end
if not bobmods.ores.settings then
  bobmods.ores.settings = {}
end

data:extend({
  {
    type = "item-subgroup",
    name = "bob-ores",
    group = "intermediate-products",
    order = "b-a",
  },
  {
    type = "item-subgroup",
    name = "bob-gems-ore",
    group = "intermediate-products",
    order = "2",
  },
  {
    type = "resource-category",
    name = "water",
  },
})

bobmods.ores.settings.UnsortedGemOre = settings.startup["bobmods-ores-unsortedgemore"].value
bobmods.ores.settings.GemsFromOtherOres = settings.startup["bobmods-ores-gemsfromotherores"].value
if bobmods.ores.settings.GemsFromOtherOres == true then
  bobmods.ores.settings.UnsortedGemOre = false
end
bobmods.ores.settings.GemProbability = settings.startup["bobmods-ores-gemprobability"].value

bobmods.ores.settings.LeadGivesNickel = settings.startup["bobmods-ores-leadgivesnickel"].value
bobmods.ores.settings.LeadNickelRatio = settings.startup["bobmods-ores-leadnickelratio"].value

bobmods.ores.settings.NickelGivesCobalt = settings.startup["bobmods-ores-nickelgivescobalt"].value
bobmods.ores.settings.NickelCobaltRatio = settings.startup["bobmods-ores-nickelcobaltratio"].value

local gems = require("prototypes.gem-catalog")
for _, gem in ipairs(gems.sorting) do
  bobmods.gems[gems.key(gem)] = settings.startup["bobmods-gems-" .. gem .. "ratio"].value
end

require("prototypes.gems") -- must be after gem changes are defined.
require("prototypes.tin-ore")
require("prototypes.lead-ore")
require("prototypes.quartz")
require("prototypes.silver-ore")
require("prototypes.zinc-ore")
require("prototypes.gold-ore")
require("prototypes.bauxite")
require("prototypes.rutile")
require("prototypes.tungsten-ore")
require("prototypes.thorium-ore")
require("prototypes.nickel-ore")
require("prototypes.cobalt-ore")
require("prototypes.gem-ore")

require("prototypes.fluids")

for _, ore in pairs(bobmods.ores) do
  -- Space Age owns both prototypes of the Vulcanus deposit. Sharing the
  -- material id does not authorize replacing its entity, icon or mining bill.
  if type(ore) == "table" and ore.name and not (mods["space-age"] and ore == bobmods.ores.tungsten) then
    bobmods.lib.resource.generate_data_stage(ore)
  end
end

-- Keep placement order: Core assigns patch set indices at registration.
for _, entry in ipairs({
  {"bauxite", "bauxite"}, {"cobaltore", "cobalt"}, {"gemsore", "gems"}, {"goldore", "gold"},
  {"leadore", "lead"}, {"nickelore", "nickel"}, {"quartz", "quartz"}, {"rutile", "rutile"},
  {"silverore", "silver"}, {"tinore", "tin"}, {"tungstenore", "tungsten"}, {"zincore", "zinc"},
  {"waterores", "water", "lithia_water"}, {"thoriumore", "thorium"},
}) do
  if settings.startup["bobmods-ores-enable" .. entry[1]].value then
    for i = 2, #entry do bobmods.ores[entry[i]].create_autoplace() end
  end
end

data.raw.item["copper-ore"].weight = 5000
data.raw.item["iron-ore"].weight = 5000
data.raw.item["stone"].weight = 2500
data.raw.item["coal"].weight = 1000
data.raw.item["uranium-ore"].weight = 20000

data.raw.item.landfill.weight = 50000 --Needed to compensate for change to stone's weight
