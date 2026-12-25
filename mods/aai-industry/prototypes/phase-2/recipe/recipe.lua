local util = require("data-util")
local raw = data.raw
-- Legacy board IDs only. The prefixed Bob boards are handled by
-- bobelectronics; applying both substitutions would charge for tablets twice.
if raw.item["stone-tablet"] then
  for _, name in ipairs({"wooden-board", "wooden-board-synthetic"}) do
    local recipe = raw.recipe[name]
    if recipe and util.replace_or_add_ingredient(recipe, nil, "stone-tablet", 1) then
      recipe.enabled = false
    end
  end
end

-- Do not create a productivity loop when the sand provider already uses
-- washed sand, or an inaccessible conversion without legacy washing.
local washed = raw.item["solid-sand"]
if washed and aai_sand_name ~= washed.name and raw.item[aai_sand_name] and raw.fluid.water
    and raw["recipe-category"]["washing-plant"] and raw.technology["water-washing-1"]
    and not raw.recipe["sand-to-solid-sand"] then
  data:extend({{
    type = "recipe", name = "sand-to-solid-sand",
    categories = {"washing-plant"}, subgroup = washed.subgroup or "raw-material",
    energy_required = 0.5, enabled = false,
    ingredients = {
      {type = "item", name = aai_sand_name, amount = 10},
      {type = "fluid", name = "water", amount = 100},
    },
    results = {{type = "item", name = washed.name, amount = 10}},
    allow_productivity = true,
  }})
end
