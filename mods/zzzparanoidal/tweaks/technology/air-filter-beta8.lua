-- Beta 8: очиститель воздуха IV открывал азот IV, не advanced chemistry IV.
-- После OV.execute; цены, прочие открытия и сами технологии азота не выравниваем.
if not mods["extendedangels"] then return end
local recipe = "angels-air-filter-4"
local target = data.raw.technology["angels-nitrogen-processing-4"]
if not target or target.max_level == "infinite" or not data.raw.recipe[recipe] then return end
require("tweaks.technology.unlock-batch").apply({{recipe, {target.name}}}, true)
