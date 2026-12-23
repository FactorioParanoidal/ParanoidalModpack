local series = require('prototypes.technology.series')
series{
    name = 'advanced-fan-research', icon = 'mir-128', order = 'y-a',
    requires = 'space-lab', pack = 'station-science',
    effect = 'worker-robot-storage', bonus = 1,
    levels = {{10, '1', 60}, {20, 'L', 120}, {'infinite', '2(L-11)', 240}},
}
