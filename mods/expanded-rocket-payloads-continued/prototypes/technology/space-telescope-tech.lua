local modutils = require('prototypes.modutils')
local series = require('prototypes.technology.series')

data:extend({{
    type = 'technology', name = 'space-telescope', icon_size = 128, order = 'y-a',
    icon = '__expanded-rocket-payloads-continued__/graphic/tess-128.png',
    effects = modutils.unlock_recipes({'space-telescope', 'space-study-the-stars', 'study-the-planet'}),
    prerequisites = {'observation-satellite', 'ground-telescope'},
    unit = {count = 20000, ingredients = modutils.full_science_pack(), time = 100},
}})

series{
    name = 'orbital-artillery-rangefinding', icon = 'orbital-artillery-rangefinding', order = 'y-a',
    requires = 'space-telescope', pack = 'planetary-data',
    effect = 'artillery-range', bonus = 0.05,
    levels = {{25, '1', 120}, {50, 'L', 240}, {'infinite', '15(L-48)', 240}},
}
