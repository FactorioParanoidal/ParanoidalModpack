local series = require("prototypes.heat-series")
local startup = settings.startup
if not (startup["bobmods-power-steam"].value or startup["bobmods-power-nuclear"].value
    or startup["bobmods-power-heatsources"].value) then return end

local function substitute(name, original, material)
  local item, technology = material[1], material[2]
  if data.raw.item[item] and data.raw.recipe[name] and bobmods.lib.recipe.replace_ingredient(name, original, item, "item") then
    if data.raw.technology[name] and data.raw.technology[technology] then
      bobmods.lib.tech.add_prerequisite(name, technology)
    end
  end
end
for tier = 2, #series do
  local spec = series[tier]
  substitute(spec.name, "steel-plate", spec.structure)
  substitute(spec.name, "copper-plate", spec.conductor)
end
