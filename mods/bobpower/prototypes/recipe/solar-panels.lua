if not settings.startup['bobmods-power-solar'].value then return end
local panels = require('prototypes.solar-series')
local function item(name, amount) return {type = 'item', name = name, amount = amount} end
local function bill(tier, size)
  local area = panels.areas[size]
  local inputs = {}
  if tier > 1 then inputs[1] = item(panels.name(tier - 1, size), 1) end
  inputs[#inputs + 1] = item(panels.circuits[tier], area * (tier == 1 and 2 or 1))
  inputs[#inputs + 1] = item('steel-plate', area * tier)
  inputs[#inputs + 1] = item('copper-plate', area * tier)
  inputs[#inputs + 1] = item('copper-cable', area * tier * 2)
  return inputs
end

local recipes = {}
for tier = 1, 3 do
  for size, seconds in ipairs(panels.seconds) do
    local name = panels.name(tier, size)
    if name == 'solar-panel' then
      -- Do not replace base time, productivity, categories or other mod data.
      data.raw.recipe[name].ingredients = bill(tier, size)
    else
      recipes[#recipes + 1] = {
        type = 'recipe', name = name, enabled = false, energy_required = seconds,
        ingredients = bill(tier, size), results = {item(name, 1)},
      }
    end
  end
end
data:extend(recipes)
if mods['space-age'] then
  for _, recipe in ipairs(recipes) do bobmods.lib.recipe.add_additional_category(recipe.name, 'electromagnetics') end
end
