local series = require('prototypes.technology.series')
series{
    name = 'space-telescope-research', icon = 'Andromeda128', order = 'y-a',
    requires = 'space-telescope', pack = 'planetary-data',
    effect = 'laboratory-speed', bonus = 0.1,
    levels = {{10, '1', 60}, {20, 'L', 120}, {'infinite', '2(L-11)', 240}},
}
