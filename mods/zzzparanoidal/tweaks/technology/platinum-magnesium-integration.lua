-- Согласованная интеграция: новые платиновые потребители и восстановление магния/углеродных пеллет.
-- Поздно, после OV.execute и восстановления модульной системы. Остальные рецептуры не меняются.
local technologies, recipes = data.raw.technology, data.raw.recipe
local function prerequisite(name, parent)
    assert(technologies[name], "Отсутствует технология: " .. name)
    assert(technologies[parent], "Отсутствует предварительная технология: " .. parent)
    bobmods.lib.tech.add_prerequisite(name, parent)
end
local function unlock(name, recipe)
    assert(technologies[name], "Отсутствует технология: " .. name)
    assert(recipes[recipe], "Отсутствует рецепт: " .. recipe)
    bobmods.lib.tech.add_recipe_unlock(name, recipe)
end
local consumers = {
    { "angels-ore-sorting-facility-5", "paranoidal-platinum-servo", 4, "angels-advanced-ore-refining-4", "paranoidal-platinum-servos" },
    { "angels-strand-casting-machine-4", "paranoidal-platinum-servo", 4, "angels-strand-casting-4", "paranoidal-platinum-servos" },
    { "angels-advanced-chemical-plant-2", "paranoidal-platinum-harness", 8, "angels-advanced-chemistry-4", "paranoidal-platinum-cabling" },
    { "angels-advanced-chemical-plant-3", "paranoidal-platinum-harness", 16, "angels-advanced-chemistry-5", "paranoidal-platinum-cabling" },
    { "satellite-communications", "paranoidal-platinum-harness", 8, "extremely-advanced-material-processing", "paranoidal-platinum-cabling" },
}
for _, row in ipairs(consumers) do
    local recipe = assert(recipes[row[1]], "Отсутствует рецепт-потребитель платины: " .. row[1])
    local inputs, found = {}, false
    for _, ingredient in ipairs(recipe.ingredients) do
        if (ingredient.type or "item") == "item" and (ingredient.name or ingredient[1]) == row[2] then
            if not found then
                local part = table.deepcopy(ingredient)
                part.type, part.name, part.amount = "item", row[2], row[3]
                part[1], part[2] = nil, nil
                inputs[#inputs + 1], found = part, true
            end
        else
            inputs[#inputs + 1] = ingredient
        end
    end
    if not found then inputs[#inputs + 1] = { type = "item", name = row[2], amount = row[3] } end
    recipe.ingredients = inputs
    prerequisite(row[4], row[5])
end
-- Clowns включает магний до OV. Поддерживаем и версию со скрытым литьём:
-- после OV восстанавливаем только два последних шага, не затрагивая добычу и слитки.
for _, name in ipairs({ "clowns-molten-magnesium-smelting", "clowns-plate-magnesium" }) do
    local recipe = assert(recipes[name], "Отсутствует рецепт магния: " .. name)
    recipe.hidden = false
    recipe.enabled = false
    local label = recipe.localised_name
    if type(label) == "table" and label[1] == "item-name.angels-void" then recipe.localised_name = nil end
    unlock("advanced-magnesium-smelting", name)
end
assert(data.raw.fluid["clowns-liquid-molten-magnesium"]).hidden = false
assert(data.raw.item["clowns-plate-magnesium"]).hidden = false
prerequisite("automation-8", "advanced-magnesium-smelting")
prerequisite("electronics-machine-5", "advanced-magnesium-smelting")
-- Normal Beta 8: 5 углерода -> 1 коксовая пеллета, 4 секунды, та же коксовая печь BI.
local pellet = assert(recipes["bi-pellet-coke-2"])
pellet.ingredients = { { type = "item", name = "angels-solid-carbon", amount = 5 } }
pellet.results = { { type = "item", name = "angels-pellet-coke", amount = 1 } }
pellet.energy_required = 4
pellet.enabled = false
unlock("bi-tech-coal-processing-2", "bi-pellet-coke-2")
-- Не переносим всю азотную ветку и не требуем позднюю химию для PMMA:
-- питательная пульпа из умеренного фермерства даёт ранний биологический ацетон.
prerequisite("plastic-pc", "angels-advanced-chemistry-5")
prerequisite("plastic-pmma", "angels-bio-nutrient-paste")
prerequisite("plastic-pmma", "angels-bio-temperate-farming-1")
prerequisite("modules", "angels-bio-temperate-farming-1")
