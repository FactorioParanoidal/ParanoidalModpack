local processing = require("prototypes.gem-processing")
local function item(name, amount) return { type = "item", name = name, amount = amount } end

local function ingredients(gem, grade)
  local prefix = "bob-" .. gem .. "-"
  if grade == 3 then return { item(prefix .. "ore", 1) } end
  if grade == 4 then
    return {
      item(prefix .. "3", 1), item("bob-grinding-wheel", 1),
      { type = "fluid", name = "water", amount = 10 },
    }
  end
  return { item(prefix .. "4", 1), item("bob-polishing-wheel", 1), item("bob-polishing-compound", 1) }
end

local times = { [3] = 1, [4] = 3.5, [5] = 17.5 }
data:extend(processing.series(function(name, grade, gem)
  return {
    type = "recipe", name = name,
    categories = { grade == 4 and "crafting-with-fluid" or "advanced-crafting" },
    enabled = false,
    auto_recycle = false,
    energy_required = times[grade],
    ingredients = ingredients(gem, grade),
    results = { item(name, grade == 3 and 4 or 1) },
    allow_productivity = grade < 5 or nil,
  }
end))
