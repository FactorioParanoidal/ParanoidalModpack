local function colour_barrel_recipe(fluid, recipe)
  if recipe and not recipe.crafting_machine_tint then
    recipe.crafting_machine_tint = { primary = fluid.base_color, secondary = fluid.flow_color }
  end
end

local recipes = data.raw.recipe
for name, fluid in pairs(data.raw.fluid) do
  local barrel = name .. "-barrel"
  colour_barrel_recipe(fluid, recipes[barrel] or recipes["fill-" .. barrel])
  colour_barrel_recipe(fluid, recipes["empty-" .. barrel])
end

if mods["aai-industry"] then
  bobmods.lib.tech.remove_recipe_unlock("glass-processing", "glass")
end

if mods["space-age"] then
  bobmods.lib.tech.global_replace_prerequisite("bob-lithium-processing", "cryogenic-science-pack")
end
