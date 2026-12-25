local ores, resource = bobmods.ores, bobmods.lib.resource
local options = ores.settings
for _, ore in pairs(ores) do
  if type(ore) == "table" and ore.name and ore.enabled then resource.generate_updates_stage(ore) end
end

local added_cobalt = require("prototypes.ore-products")(false)
if options.GemsFromOtherOres and data.raw.resource.coal then data.raw.resource.coal.subgroup = "bob-ores" end
-- Plates reads this flag for its oxide recipe. Publishing a by-product does
-- not register a new patch and an absent host cannot supply the product.
if added_cobalt then ores.cobalt.enabled = true end
if not ores.cobalt.enabled then
  bobmods.lib.item.hide(ores.cobalt.name)
  bobmods.lib.item.hide_entity("resource", ores.cobalt.name)
end

-- Without dedicated water miners, pumpjacks also serve both groundwater types.
if not data.raw["mining-drill"]["bob-water-miner-1"] then
  bobmods.lib.machine.type_if_add_resource_category("mining-drill", "basic-fluid", "water")
end

if settings.startup["bobmods-ores-infiniteore"].value then
  for _, ore in pairs(data.raw.resource) do
    ore.infinite = true
    ore.minimum, ore.normal = ore.minimum or 35, ore.normal or 350
    ore.infinite_depletion_amount = ore.infinite_depletion_amount or 1
    ore.resource_patch_search_radius = ore.resource_patch_search_radius or 12
  end
end
local function group(names)
  for _, name in ipairs(names) do
    local item = data.raw.item[name]
    if item then item.subgroup = "bob-ores" end
  end
end
group({"coal", "stone", "iron-ore", "copper-ore", "uranium-ore"})
if mods["space-age"] then group({"calcite", "holmium-ore", "tungsten-ore"}) end
