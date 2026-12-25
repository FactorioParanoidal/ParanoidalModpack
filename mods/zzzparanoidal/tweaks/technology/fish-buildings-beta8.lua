-- Beta 8: аквариум II открывался вместе с разведением рыбы; III — отдельным узлом.
-- Нынешняя технология -4 открывает постройку III: соответствие по роли, не суффиксу.
-- После OV.execute; рыб 0–2 и характеристики аквариумов не возвращаем.
local technologies = data.raw.technology
local second = technologies["angels-bio-refugium-fish-2"]
local redundant = technologies["angels-bio-refugium-fish-3"]
local third = technologies["angels-bio-refugium-fish-4"]
local recipe = "angels-bio-refugium-fish-2"
local parents = {recipe, "chemical-science-pack", "processing-unit", "angels-titanium-smelting-1"}
local research = require("tweaks.technology.finite-research")
if second and redundant and third and data.raw.recipe[recipe] and data.raw.recipe["angels-bio-refugium-fish-3"]
	and second.max_level ~= "infinite" and redundant.max_level ~= "infinite"
	and research.apply(third.name, parents, research.unit(100, 30, 3)) then
	require("tweaks.technology.unlock-batch").apply({{recipe, {second.name}}}, true)
	-- Display the third active tier without renaming the saved technology ID.
	third.localised_name = { "technology-name.paranoidal-fish-farm-3" }
	research.retire({redundant.name})
end
