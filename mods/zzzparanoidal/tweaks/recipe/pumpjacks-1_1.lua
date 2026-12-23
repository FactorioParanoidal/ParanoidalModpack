-- The missing 1.1 tier used titanium, processing units and two advanced frames.
-- Do not change the top tier's ingredient or research independently of MK4.
local raw, api, tech = data.raw, bobmods.lib.recipe, bobmods.lib.tech
local name, previous, top = "paranoidal-pumpjack-4", "bob-pumpjack-2", "bob-pumpjack-3"
local recipe, technology = raw.recipe[name], raw.technology["paranoidal-pumpjacks-4"]
local top_recipe, top_technology = raw.recipe[top], raw.technology["bob-pumpjacks-4"]
if not (recipe and technology and top_recipe and top_technology and raw.item[previous] and raw.item[name]) then return end
local inputs = api.prepare_ingredients({
    {type = "item", name = previous, amount = 2},
    {type = "item", name = "bob-titanium-plate", amount = 20},
    {type = "item", name = "bob-titanium-gear-wheel", amount = 10},
    {type = "item", name = "processing-unit", amount = 5},
    {type = "item", name = "bob-titanium-pipe", amount = 10},
    {type = "item", name = "advanced-structure-components", amount = 2},
})
if not inputs then return end
local upgrade = api.prepare_changes(top_recipe, {{"replace", previous, name}})
if not upgrade then return end
recipe.ingredients, recipe.energy_required, recipe.allow_productivity = inputs, 5, false
top_recipe.ingredients = upgrade
top_recipe.localised_name = {"entity-name.paranoidal-pumpjack-5"}
for _, prerequisite in ipairs({"processing-unit", "bob-titanium-processing", "angels-metallurgy-3"}) do
    if raw.technology[prerequisite] then tech.add_prerequisite(technology.name, prerequisite) end
end
tech.add_prerequisite(top_technology.name, technology.name)
top_technology.localised_name = {"technology-name.paranoidal-pumpjacks-5"}
if mods.recycler then
    api.update_recycling_recipe_single(name, false)
    api.update_recycling_recipe_single(top, false)
end
