local locale = "paranoidal-production-tooltip."

local function direct_smelting_product(ore_name, recipe)
    if not recipe or recipe.hidden or not recipe.categories or recipe.categories[1] ~= "smelting"
        or not recipe.ingredients or #recipe.ingredients ~= 1 then
        return
    end
    local ingredient = recipe.ingredients[1]
    if ingredient.type ~= "item" or ingredient.name ~= ore_name then return end

    local product
    for _, result in ipairs(recipe.results or {}) do
        if result.type ~= "item" then return end
        if result.name ~= "angels-slag" then
            if product then return end
            product = data.raw.item[result.name]
            if not product then return end
        end
    end
    return product
end

-- Use the actual output of each build-specific furnace recipe, not the sorting result.
for ore_name, recipe_name in pairs({
    ["angels-ore1-crushed"] = "iron-plate",
    ["angels-ore3-crushed"] = "copper-plate",
    ["angels-ore4-crushed"] = "glass-from-ore4",
    ["angels-ore5-crushed"] = "angels-ore5-crushed-smelting",
    ["angels-ore6-crushed"] = "angels-ore6-crushed-smelting",
}) do
    local ore = data.raw.item[ore_name]
    local product = direct_smelting_product(ore_name, data.raw.recipe[recipe_name])
    if ore and product then
        local hint = {
            locale .. "direct-smelting",
            "[img=item/" .. product.name .. "]",
            {"item-name." .. product.name},
        }
        local previous = ore.localised_description
        ore.localised_description = previous and {"", hint, "\n", previous} or hint
    end
end

for _, entry in ipairs({
    {data.raw.item["angels-filter-ceramic-used"], "spent-ceramic-filter"},
    {data.raw.fluid["angels-slag-slurry"], "slag-slurry"},
    {data.raw.recipe["angels-roll-invar-casting-fast"], "invar-coolant"},
}) do
    local prototype = entry[1]
    if prototype and not prototype.localised_description then
        prototype.localised_description = {locale .. entry[2]}
    end
end
