local modutils = require('prototypes.modutils')
local deliveries = require('prototypes.deliveries')
local function technology(name, icon, prerequisites, count, time, packs)
    return {
        type = 'technology', name = name, icon_size = 128,
        icon = '__expanded-rocket-payloads-continued__/graphic/' .. icon .. '.png',
        prerequisites = prerequisites, unit = {count = count, ingredients = packs or modutils.full_science_pack(), time = time},
    }
end

local fabricators = technology('orbital-autonomous-fabricators', 'space-fabricator-advanced-128',
    {'vacuum-smelting', 'orbital-assembler-power-problem'}, 225000, 100)
fabricators.effects = modutils.unlock_recipes(deliveries.unlocks())
fabricators.order = 'y-b'
data:extend({
    technology('space-assembler-theory', 'space-fabricator-basic-128', {'asteroid-mining'}, 50000, 120),
    technology('vacuum-smelting', 'space-smelting', {'space-assembler-theory'}, 1000, 240, {{'station-science', 1}}),
    technology('orbital-assembler-power-problem', 'power-problem-128', {'space-assembler-theory'}, 75000, 100),
    fabricators,
})
