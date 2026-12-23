local item_sounds = require('__base__.prototypes.item_sounds')
local catalog = require('prototypes.catalog')
local sites = require('sites')
local items = {}

for stage = 1, 6 do
    items[#items + 1] = {
        type = 'item', name = 'rsc-building-stage' .. stage,
        localised_name = {'recipe-name.rsc-construction-stage' .. stage},
        icon = '__Rocket-Silo-Construction__/graphics/icon/stage' .. stage .. '.png', icon_size = 64,
        subgroup = 'raw-material', hidden = true, order = 'rsc-construction', stack_size = 100,
    }
end

for _, variant in ipairs(catalog) do
    local main = variant == sites.main
    items[#items + 1] = {
        type = 'item', name = variant.kit, icons = catalog.icons(variant),
        subgroup = main and 'defensive-structure' or data.raw.item[variant.final].subgroup or 'rocket-logistics',
        order = main and 'e[rocket-silo]' or 'b', place_result = variant.machines[1], stack_size = 1,
        inventory_move_sound = item_sounds.mechanical_large_inventory_move,
        pick_sound = item_sounds.mechanical_large_inventory_pickup,
        drop_sound = item_sounds.mechanical_large_inventory_move,
        weight = main and 10 * tons or nil,
    }
end

data:extend(items)
