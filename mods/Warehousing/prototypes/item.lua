--[[ Copyright (c) 2017 David-John Miller AKA Anoyomouse
 * Part of the Warehousing mod. Extended by dgw 2021, ported to 2.0 by anoyomouse 2024.
 * See License.txt in the project directory for license information.
--]]
local catalogue = require('prototypes.catalogue')
local sounds = require('__base__.prototypes.item_sounds')
local items = {}
local function add(name, icon, subgroup, order, hidden)
    items[#items + 1] = {
        type = 'item', name = name, place_result = name, hidden = hidden,
        icon = '__Warehousing__/graphics/icons/' .. icon .. '.png', icon_size = 64,
        inventory_move_sound = sounds.metal_chest_inventory_move,
        pick_sound = sounds.metal_chest_inventory_pickup,
        drop_sound = sounds.metal_chest_inventory_move,
        subgroup = subgroup, order = order, stack_size = 15
    }
end

for _, family in ipairs(catalogue.families) do
    for _, mode in ipairs(catalogue.modes) do
        local name = family.name .. '-' .. mode.name
        if mode.tier == 0 then
            add(name, name, 'storage', 'a[items]-c[' .. family.name .. ']')
        else
            local order = 'b[storage]-' .. mode.order .. '[' .. mode.name .. '-chest]-' .. family.order .. '[' .. family.name .. ']'
            add(name, name, 'logistic-network', order)
        end
    end
end
for i = #catalogue.families, 1, -1 do
    local family = catalogue.families[i]
    local name = 'linked-' .. family.name
    add(name, family.name .. '-linked', 'other', 'a[items]-a[linked-chest]-' .. family.order .. '[' .. name .. ']', true)
end
data:extend(items)
