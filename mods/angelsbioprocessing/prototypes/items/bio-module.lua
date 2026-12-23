local series = require("prototypes.yield-tiers")
local prototypes = {{type = "module-category", name = series.category}}
for i, row in ipairs(series.tiers) do
  prototypes[#prototypes + 1] = {
    type = "module", name = row.name, category = series.category, tier = i,
    localised_description = {"item-description." .. row.name},
    icon = "__angelsbioprocessinggraphics__/graphics/icons/" .. row.icon, icon_size = 64,
    subgroup = row.bob and series.base or "module",
    order = row.bob and "b-y-" .. i or "d[yield]-a[" .. series.base .. "-" .. i .. "]",
    stack_size = 50, effect = {productivity = row.productivity, pollution = row.pollution},
  }
end
if mods.bobmodules then
  prototypes[#prototypes + 1] = {type = "item-subgroup", name = series.base, group = "bobmodules", order = "f-9"}
end
data:extend(prototypes)
