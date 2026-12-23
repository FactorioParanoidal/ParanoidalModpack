local catalog = require("prototypes.recipe.families")
local group = "bobmodules"
local entries = {
  {type = "module-category", name = "pollution-clean"},
  {type = "module-category", name = "pollution-create"},
  {type = "module-category", name = "god"},
  {type = "item-group", name = group, order = "b-m", icon = "__base__/graphics/technology/module.png", icon_size = 256},
}
local function row(name, order)
  entries[#entries + 1] = {type = "item-subgroup", name = name, group = group, order = "f-" .. order}
end
for index = 1, 4 do row("bob-module-intermediates-" .. index, "0" .. (index - 1)) end
for index, family in ipairs(catalog.families) do row(family.key .. "-module", string.format("%02d", index + 3)) end
row("god-module", "aa")
row("module-beacon", "zz")
data:extend(entries)
