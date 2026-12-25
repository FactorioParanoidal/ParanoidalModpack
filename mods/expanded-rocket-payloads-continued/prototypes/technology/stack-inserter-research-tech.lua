local series = require('prototypes.technology.series')
series{
    name = 'stack-inserter-research', icon_path = '__base__/graphics/technology/bulk-inserter.png', icon_size = 256,
    requires = 'autonomous-space-mining-drones', pack = 'station-science', order = 'y-a', upgrade = true,
    effect = 'bulk-inserter-capacity-bonus', bonus = 2,
    levels = {{4, '1', 120}, {9, 'L', 120}, {14, 'L', 240}, {'infinite', '2(L-7)', 240}},
}
