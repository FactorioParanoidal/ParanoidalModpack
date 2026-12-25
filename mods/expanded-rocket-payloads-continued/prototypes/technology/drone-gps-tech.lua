local series = require('prototypes.technology.series')
series{
    name = 'robot-global-positioning-system', icon = 'gps', order = 'z-z',
    requires = 'observation-satellite', pack = 'planetary-data',
    effect = 'worker-robot-speed', bonus = 0.1,
    levels = {{10, '1', 60}, {20, 'L', 240}, {'infinite', '2(L-11)', 240}},
}
