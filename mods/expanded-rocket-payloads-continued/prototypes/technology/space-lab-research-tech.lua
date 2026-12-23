local series = require('prototypes.technology.series')
series{
    name = 'Space-Lab-Research', icon_path = '__base__/graphics/technology/research-speed.png', icon_size = 256,
    requires = 'space-lab', pack = 'station-science', order = 'z-z', upgrade = true,
    effect = 'laboratory-productivity', bonus = 0.01,
    levels = {
        {20, '1', 120}, {40, '2', 120},
        {60, '6', 240, order = 'zzzz'}, {'infinite', '2(L-51)', 240, order = 'zzzz'},
    },
}
