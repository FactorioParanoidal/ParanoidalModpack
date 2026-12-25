if not mods["bobwarfare"] then return end
local OV = angelsmods.functions.OV
local api = angelsmods.functions

-- Warfare's fluid and its production recipe can be supplied independently.
local function apply_icons(name, icon, size, formula)
  local fluid, recipe = data.raw.fluid[name], data.raw.recipe[name]
  if fluid then
    fluid.icon = nil
    fluid.icons = api.create_liquid_fluid_icon({ icon, size }, formula)
  end
  if recipe then
    recipe.icon = nil
    recipe.icons = api.create_liquid_recipe_icon({ { icon, size } }, formula)
  end
  return fluid
end

apply_icons("bob-sulfuric-nitric-acid", "__bobwarfare__/graphics/icons/sulfuric-nitric-acid.png", 32, "NSO")
if apply_icons("bob-nitroglycerin", "__bobwarfare__/graphics/icons/nitroglycerin.png", 64, "CNO") then
  api.move_item("bob-nitroglycerin", "angels-petrochem-nitrogen-fluids", "ob", "fluid")
  OV.barrel_overrides("bob-nitroglycerin", "vanilla")
end

local overhaul = settings.startup["bobmods-warfare-spidertron-overhaul"]
if overhaul and overhaul.value and angelsmods.trigger.rubber and data.raw.technology["bob-walking-vehicle"] then
  OV.add_prereq("bob-walking-vehicle", "angels-rubbers")
end
