local modutils = require('prototypes.modutils')
local names = {'mining-shuttle', 'iron-dropship-unboxing', 'copper-dropship-unboxing', 'refurbish-mining-shuttle'}
if mods['space-age'] then names[#names + 1] = 'multiore-dropship-unboxing' end
data:extend({{
    type = 'technology', name = 'asteroid-mining', icon_size = 128, order = 'y-a',
    icon = '__expanded-rocket-payloads-continued__/graphic/space-mining-128.png',
    effects = modutils.unlock_recipes(names), prerequisites = {'autonomous-space-mining-drones', 'space-shuttle'},
    unit = {count = 100000, ingredients = modutils.full_science_pack(), time = 80},
}})
