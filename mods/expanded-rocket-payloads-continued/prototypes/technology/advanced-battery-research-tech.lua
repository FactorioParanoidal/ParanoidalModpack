local series = require('prototypes.technology.series')
series{
    name = 'advanced-battery-research', icon = 'iss-128', order = 'y-a',
    requires = 'space-lab', pack = 'station-science',
    effect = 'worker-robot-battery', bonus = 0.1,
    levels = {{10, '1', 60}, {20, 'L', 120}, {'infinite', '5(L-17)', 240}},
}
