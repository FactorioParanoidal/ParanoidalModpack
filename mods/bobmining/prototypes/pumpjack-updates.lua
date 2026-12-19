if not settings.startup["bobmods-mining-pumpjacks"].value then return end
local replace = require("prototypes.materials").replace
replace("pumpjack", nil, nil, "iron-gear-wheel", "bob-steel-gear-wheel", "pipe", "bob-steel-pipe")
replace("bob-pumpjack-1", "bob-pumpjacks-2", "bob-aluminium-processing", "steel-plate", "bob-aluminium-plate")
replace("bob-pumpjack-1", "bob-pumpjacks-2", "bob-cobalt-processing", "iron-gear-wheel", "bob-cobalt-steel-gear-wheel")
replace("bob-pumpjack-1", nil, nil, "pipe", "bob-aluminium-pipe")
replace("bob-pumpjack-2", "bob-pumpjacks-3", "bob-titanium-processing",
  "steel-plate", "bob-titanium-plate", "iron-gear-wheel", "bob-titanium-gear-wheel", "pipe", "bob-titanium-pipe")
replace("bob-pumpjack-3", "bob-pumpjacks-4", "bob-nitinol-processing", "steel-plate", "bob-nitinol-alloy")
replace("bob-pumpjack-3", "bob-pumpjacks-4", "bob-tungsten-processing",
  "iron-gear-wheel", "bob-tungsten-gear-wheel", "pipe", "bob-tungsten-pipe")
replace("bob-pumpjack-3", "bob-pumpjacks-4", "bob-advanced-processing-unit", "processing-unit", "bob-advanced-processing-unit")

if mods["Krastorio2"] and data.raw["resource-category"].oil then
  for tier = 1, 3 do
    local pump = data.raw["mining-drill"]["bob-pumpjack-" .. tier]
    local categories = pump and pump.resource_categories
    if categories then
      local found = false
      for _, category in ipairs(categories) do if category == "oil" then found = true; break end end
      if not found then categories[#categories + 1] = "oil" end
    end
  end
end
