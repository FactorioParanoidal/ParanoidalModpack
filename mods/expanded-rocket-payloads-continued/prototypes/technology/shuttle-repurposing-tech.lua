local modutils = require('prototypes.modutils')
local shuttles = require('prototypes.shuttles')
-- Repurposing the fabricator shuttle belongs to the later fabricator research.
local unlocks = {}
for i = 1, 3 do unlocks[i] = 'repurpose-' .. shuttles[i].id end
data:extend({{
    type = 'technology', name = 'shuttle-repurposing', icon_size = 128,
    icon = '__expanded-rocket-payloads-continued__/graphic/shuttle-repurposeing-128.png',
    effects = modutils.unlock_recipes(unlocks), prerequisites = {'spy-shuttle'}, order = 'y-b',
    unit = {count = 40000, ingredients = modutils.full_science_pack(), time = 80},
}})
