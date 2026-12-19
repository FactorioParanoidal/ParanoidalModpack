local packs = {"automation-science-pack", "logistic-science-pack", "chemical-science-pack",
  "production-science-pack", "utility-science-pack"}

-- Each technology owns its ingredients and effects: later OV and the pack's
-- chemical research layer replace these independently. Glass is optional.
local function polymer(id, count, pack_count, prerequisites, recipes)
  local ingredients, effects = {}, {}
  for i = 1, pack_count do ingredients[i] = {packs[i], 1} end
  for i, recipe in ipairs(recipes) do effects[i] = {type = "unlock-recipe", recipe = recipe} end
  return {
    type = "technology", name = "plastic-" .. id,
    icon = "__base__/graphics/technology/plastics.png", icon_size = 256,
    prerequisites = prerequisites, effects = effects,
    unit = {count = count, ingredients = ingredients, time = 30},
  }
end

data:extend({
  polymer("abs", 75, 5,
    {"angels-plastic-3", "angels-nitrogen-processing-2", "angels-advanced-chemistry-5"},
    {"liquid-plastic-abs"}),
  polymer("pvc", 75, 3,
    {"angels-plastic-2", "angels-chlorine-processing-2"},
    {"liquid-plastic-pvc"}),
  polymer("pmma", 100, 5,
    {"angels-nitrogen-processing-2", "angels-advanced-chemistry-2"},
    {"pmma-synthesis", "liquid-plastic-pmma"}),
  polymer("pc", 75, 5,
    {"angels-advanced-chemistry-5", "angels-chlorine-processing-1"},
    {"pc-synthesis", "liquid-plastic-pc"}),
})
