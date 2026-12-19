-- Beta 8 adds three structure components, not a second definition of the bill
-- of materials. Keep earlier substitutions and the fields on other ingredients.
local recipe = data.raw.recipe['ued-large-db']
local name = 'intermediate-structure-components'
if not (recipe and recipe.ingredients and data.raw.item[name]) then return end
local ingredients = {}
local found = false
for i, old in ipairs(recipe.ingredients) do
    if (old.type or 'item') == 'item' and (old.name or old[1]) == name then
        local item = table.deepcopy(old)
        if item.name then item.amount = 3 else item[2] = 3 end
        ingredients[i], found = item, true
    else
        ingredients[i] = old
    end
end
if not found then ingredients[#ingredients+1] = {type='item', name=name, amount=3} end
recipe.ingredients = ingredients
