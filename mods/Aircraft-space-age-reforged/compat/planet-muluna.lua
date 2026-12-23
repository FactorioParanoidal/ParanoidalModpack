if not mods["planet-muluna"] then return end
local helper = require("lib.data-util")
local technology = data.raw.technology.afterburner
if not technology or technology.research_trigger or not technology.unit then return end
local unit = table.deepcopy(technology.unit)
for i = #unit.ingredients, 1, -1 do
  local ingredient = unit.ingredients[i]
  if (ingredient.name or ingredient[1]) == "space-science-pack" then table.remove(unit.ingredients, i) end
end
if #unit.ingredients == 0 then return end
unit.count, unit.count_formula = 500, nil
technology.unit = unit
helper.remove_prerequisite("afterburner", "space-science-pack")
