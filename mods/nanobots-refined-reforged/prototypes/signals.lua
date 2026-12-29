local group = {
    type = 'item-subgroup',
    name = 'nanobot-signals',
    group = 'signals',
    order = 'zzzzzz'
}

local function signal(name, file, order)
    return {
        type = 'virtual-signal',
        name = name,
        icon = '__nanobots-refined-reforged__/graphics/icons/signals/' .. file,
        icon_size = 64,
        subgroup = group.name,
        order = '[nano-signal]-' .. order
    }
end

-- Keep the existing sort keys, including the gaps between commands.
data:extend {
    group,
    signal('nano-signal-chop-trees', 'chop-trees.png', 'a'),
    signal('nano-signal-item-on-ground', 'item-on-ground.png', 'b'),
    signal('nano-signal-deconstruct-finished-miners', 'deconstruct-miners.png', 'e'),
    signal('nano-signal-catch-fish', 'remove-fish.png', 'f'),
    signal('nano-signal-closest-roboport', 'closest-roboport.png', 'z')
}
