-- The Beta 8 addition is three components in total. Respect substitutions
-- in other rows and detach the list from recipes derived from the same donor.
local recipe = data.raw.recipe["ued-large-db"]
local name = "intermediate-structure-components"
if not (recipe and recipe.ingredients and data.raw.item[name]) then return end

local keys = {}
for key in pairs(recipe.ingredients) do
    if type(key) == "number" then keys[#keys + 1] = key end
end
table.sort(keys)
local ingredients, found = {}, false
for _, key in ipairs(keys) do
    local old = recipe.ingredients[key]
    local component = (old.type or "item") == "item" and (old.name or old[1]) == name
    if not component or not found then
        local item = table.deepcopy(old)
        if component then
            found = true
            if item.name then item.amount = 3 else item[2] = 3 end
        end
        ingredients[#ingredients + 1] = item
    end
end
if not found then ingredients[#ingredients + 1] = {type = "item", name = name, amount = 3} end
recipe.ingredients = ingredients
