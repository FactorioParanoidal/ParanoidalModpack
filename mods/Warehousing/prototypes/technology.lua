--[[ Copyright (c) 2017 David-John Miller AKA Anoyomouse
 * Part of the Warehousing mod. See License.txt for license information.
 * Ported to 2.0 by anoyomouse 2024.
--]]
local catalogue = require('prototypes.catalogue')
local unlocks = {[0] = {}, [1] = {}, [2] = {}}
for _, family in ipairs(catalogue.families) do
    for _, mode in ipairs(catalogue.modes) do
        local effects = unlocks[mode.tier]
        effects[#effects + 1] = {type = 'unlock-recipe', recipe = family.name .. '-' .. mode.name}
    end
end

local function technology(name, tier, order, prerequisites, count)
    local packs = {{'automation-science-pack', 1}, {'logistic-science-pack', 1}}
    if tier == 2 then
        packs[3] = {'chemical-science-pack', 1}
        packs[4] = {'utility-science-pack', 1}
    end
    return {
        type = 'technology', name = name, order = order,
        icon = '__Warehousing__/graphics/research/' .. name .. '.png', icon_size = 256,
        effects = unlocks[tier], prerequisites = prerequisites,
        unit = {count = count, ingredients = packs, time = 30}
    }
end

data:extend({
    technology('warehouse-research', 0, 'c-a', {'steel-processing'}, 50),
    technology('warehouse-logistics-research-1', 1, 'c-k-a',
        {'warehouse-research', 'robotics', 'concrete', 'advanced-circuit'}, 150),
    technology('warehouse-logistics-research-2', 2, 'c-k-b',
        {'warehouse-logistics-research-1', 'logistic-system'}, 300)
})
