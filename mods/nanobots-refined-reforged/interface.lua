local events = require('scripts/events')
local flights = require('scripts/flights')
local interface = {queue_resets={}, queue_counts={}}

function interface.reset_mod(are_you_sure)
    local actor = game.player
    if not are_you_sure then
        game.print({'nanobots.reset-declined'})
        return
    end
    -- Retire flight markers and settle reserved stock before clearing work.
    -- Unplaced refunds, including script inventories, still belong to players.
    flights.reset()
    local debts, clones = storage.nano_refunds, storage.nano_interface_clones
    for key in pairs(storage) do storage[key] = nil end
    storage.nano_refunds, storage.nano_interface_clones = debts, clones
    events.dispatch('on_init')
    if actor and actor.valid and actor.name ~= '' then game.print({'nanobots.reset-by', actor.name})
    else game.print({'nanobots.reset'}) end
end

function interface.reset_queue(queue)
    queue = queue or 'nano_queue'
    local reset = interface.queue_resets[queue]
    if reset then
        reset()
        game.print({'nanobots.queue-reset', queue})
    end
end

function interface.count_queue(queue)
    queue = queue or 'nano_queue'
    local count = interface.queue_counts[queue]
    local jobs, keys = 0, 0
    if count then jobs, keys = count() end
    game.print({'nanobots.queue-count', jobs, keys})
end
return interface
