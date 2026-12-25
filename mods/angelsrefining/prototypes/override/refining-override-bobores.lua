local OV = angelsmods.functions.OV

-------------------------------------------------------------------------------
-- BARRELING PUMPS ------------------------------------------------------------
-------------------------------------------------------------------------------
if mods["bobores"] then
  OV.disable_recipe({
    "bob-lithia-water", -- lithia water
  })
  angelsmods.functions.hide("bob-lithia-water")
end
