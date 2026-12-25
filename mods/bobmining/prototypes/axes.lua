if not settings.startup["bobmods-mining-miningaxes"].value then return end
local series = require("prototypes.series")
local base = data.raw.technology["steel-axe"]
if not base then return end
base.upgrade = true
for i, effect in ipairs(base.effects or {}) do
  if effect.type == "character-mining-speed" then
    base.effects = table.deepcopy(base.effects)
    base.effects[i].modifier = 0.5
    break
  end
end

local materials = {
  { "steel-axe", "steel-processing", "steel-plate" },
  { "bob-cobalt-steel-axe", "bob-cobalt-processing", "bob-cobalt-steel-alloy" },
  { "bob-titanium-axe", "bob-titanium-processing", "bob-titanium-plate" },
  { "bob-tungsten-axe", "bob-tungsten-processing", "tungsten-carbide" },
}
local function available(technology, item)
  return mods.bobplates and data.raw.technology[technology] and data.raw.item[item]
end
if available("bob-alloy-processing", "bob-bronze-alloy") then
  base.localised_name = { "technology-name.bob-bronze-axe" }
  local prerequisites = {}
  for _, name in ipairs(base.prerequisites or {}) do
    if name ~= "steel-processing" and name ~= "bob-alloy-processing" then prerequisites[#prerequisites + 1] = name end
  end
  prerequisites[#prerequisites + 1] = "bob-alloy-processing"
  base.prerequisites = prerequisites
  local trigger = base.research_trigger
  if trigger and trigger.type == "craft-item" and trigger.item == "steel-plate" then
    base.research_trigger = table.deepcopy(trigger)
    base.research_trigger.item = "bob-bronze-alloy"
  end
end

local technologies, previous = {}, "steel-axe"
for index, material in ipairs(materials) do
  local level = index + 1
  local tech = {
    type = "technology", name = "bob-steel-axe-" .. level, upgrade = true,
    icon_size = 256, icon = "__base__/graphics/technology/steel-axe.png",
    prerequisites = { previous }, effects = { { type = "character-mining-speed", modifier = level == 5 and 1 or 0.5 } },
  }
  if available(material[2], material[3]) then
    tech.localised_name = { "technology-name." .. material[1] }
    tech.prerequisites[2] = material[2]
    tech.research_trigger = { type = "craft-item", item = material[3], count = 50 }
  else
    tech.localised_name = { "", { "technology-name.steel-axe" }, " " .. level }
    tech.unit = series.unit(index == 1 and 150 or 250, math.max(2, index), math.max(30, level * 10))
  end
  technologies[index], previous = tech, tech.name
end
data:extend(technologies)
