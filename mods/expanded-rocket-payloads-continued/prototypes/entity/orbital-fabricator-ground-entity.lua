local workshop = require('prototypes.entity.workshop')
local station = workshop{
    name = 'ground-auto-fabricator', icon = 'auto-fabricator-32', image = 'auto_fabricator-ground-station-220-220',
    width = 220, height = 220, shift = -0.1, radius = 3.4, mine = 3,
    slots = 10, categories = {'auto-fabricator'}, effects = {'consumption', 'speed', 'pollution'},
    ingredients = 10, speed = 5, power = '500MW', drain = '100MW',
}
data:extend({station})
