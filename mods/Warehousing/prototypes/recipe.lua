--[[ Copyright (c) 2017 David-John Miller AKA Anoyomouse
 * Part of the Warehousing mod. See License.txt for license information.
 * Ported to 2.0 by anoyomouse 2024.
--]]
local catalogue = require('prototypes.catalogue')
local function item(name, amount) return {type = 'item', name = name, amount = amount} end
local recipes = {}
for _, family in ipairs(catalogue.families) do
    local basic = family.name .. '-basic'
    for _, mode in ipairs(catalogue.modes) do
        local name = family.name .. '-' .. mode.name
        local ingredients
        if mode.tier == 0 then
            ingredients = {item('steel-plate', family.steel), item('stone-brick', family.bricks), item('iron-chest', family.chests)}
        else
            ingredients = {item(basic, 1), item(mode.name .. '-chest', 1),
                item('advanced-circuit', family.circuits), item('concrete', family.concrete)}
        end
        recipes[#recipes + 1] = {
            type = 'recipe', name = name, enabled = false,
            energy_required = mode.tier == 0 and 30 or 5,
            ingredients = ingredients, results = {item(name, 1)}
        }
    end
end
-- Editor-only linked containers never enter the recipe or unlock lists.
data:extend(recipes)
