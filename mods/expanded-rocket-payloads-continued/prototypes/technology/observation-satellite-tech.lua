local modutils = require('prototypes.modutils')
local series = require('prototypes.technology.series')

data:extend({{
    type = 'technology', name = 'observation-satellite', icon_size = 128, order = 'y-x',
    icon = '__expanded-rocket-payloads-continued__/graphic/observation-sat-128.png',
    effects = modutils.unlock_recipes({'observation-satellite'}),
    prerequisites = {'extremely-advanced-material-processing'},
    unit = {count = 10000, ingredients = modutils.full_science_pack(), time = 40},
}})

series{
    name = 'orbital-prospecting', icon = 'orbital-prospecting', upgrade = true,
    requires = 'observation-satellite', pack = 'planetary-data',
    effect = 'mining-drill-productivity-bonus', bonus = 0.02,
    levels = {{50, 'L', 120}, {'infinite', '2(L-26)', 120, order = 'y-b'}},
}
