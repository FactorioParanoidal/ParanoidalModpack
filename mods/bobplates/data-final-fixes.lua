local function colour_barrel_recipe(fluid, recipe)
  if recipe and not recipe.crafting_machine_tint then
    recipe.crafting_machine_tint = {primary = table.deepcopy(fluid.base_color), secondary = table.deepcopy(fluid.flow_color)}
  end
end

local recipes = data.raw.recipe
for name, fluid in pairs(data.raw.fluid) do
  local barrel = name .. "-barrel"
  colour_barrel_recipe(fluid, recipes[barrel])
  colour_barrel_recipe(fluid, recipes["fill-" .. barrel])
  colour_barrel_recipe(fluid, recipes["empty-" .. barrel])
end

if mods["aai-industry"] and recipes.glass and recipes.glass.hidden and recipes["bob-glass"]
    and data.raw.technology["glass-processing"] then
  bobmods.lib.tech.remove_recipe_unlock("glass-processing", "glass")
end

if mods["space-age"] then
  local old, replacement = data.raw.technology["bob-lithium-processing"], data.raw.technology["lithium-processing"]
  if old and old.hidden and replacement and not replacement.hidden and replacement.enabled ~= false
      and data.raw.technology["cryogenic-science-pack"] then
    bobmods.lib.tech.global_replace_prerequisite(old.name, "cryogenic-science-pack")
  end
end
