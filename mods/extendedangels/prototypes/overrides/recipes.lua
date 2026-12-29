local OV = angelsmods.functions.OV

-- Original tiers inherit their order from the item. Check by recipe ID
-- even when another mod provided it without Angel's Bio Processing.
local bio = require("prototypes.bio-families")
for _, family in ipairs(bio.families) do
  for tier = 1, family.donor do
    local recipe = data.raw.recipe[family[tier]]
    if recipe then recipe.order = nil end
  end
end

--Hide Recipes
if mods["bobplates"] then
  OV.disable_recipe({ "bob-copper-tungsten-alloy" })
  OV.disable_recipe({ "tungsten-carbide" })
end
OV.disable_recipe({ "angels-pellet-tungsten-smelting" })

--Productivity Overrides
angelsmods.functions.allow_productivity("angels-plate-tungsten-carbide")
angelsmods.functions.allow_productivity("angels-molten-copper-tungsten-smelting-1")
angelsmods.functions.allow_productivity("angels-titanium-concrete-brick")
