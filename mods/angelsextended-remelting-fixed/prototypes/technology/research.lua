-- Only the progression of packs and the base artwork are common. The two
-- families supply their own prerequisites, effects and icon dimensions.
local packs = {
  "automation-science-pack", "logistic-science-pack", "chemical-science-pack",
  "production-science-pack", "utility-science-pack",
}

return function(name, count, parents, effects, size, mipmaps)
  local ingredients = {}
  for i = 1, count do ingredients[i] = { packs[i], 1 } end
  return {
    type = "technology", name = name,
    icon = "__angelssmeltinggraphics__/graphics/technology/induction-furnace-tech.png",
    icon_size = size, icon_mipmaps = mipmaps,
    prerequisites = parents, effects = effects,
    unit = { count = 50, ingredients = ingredients, time = 30 }, order = "c-a",
  }
end
