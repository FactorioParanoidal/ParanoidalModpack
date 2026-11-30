local events = require('scripts/events')
local Queue = require('scripts/hash_queue')
local interface = {}

-- Queue resets, run by reset_queue(name); scripts/roboport-interface.lua adds 'cell_queue'.
interface.queue_resets = {}

function interface.reset_mod(are_you_sure)
    local name = game.player and game.player.name
    local named = name and name ~= ''
    if are_you_sure then
        storage = {}
        events.dispatch('on_init')
        game.print(named and 'Полный сброс выполнен игроком ' .. name or 'Полный сброс выполнен')
    else
        game.print(named and 'Полный сброс запущен, но уверенности у игрока ' .. name .. ' не было'
            or 'Полный сброс не подтверждён')
    end
end

function interface.reset_queue(queue)
    queue = queue or 'nano_queue'
    local reset = interface.queue_resets[queue]
    if storage[queue] and reset then
        game.print('Сброс очереди ' .. queue)
        reset()
    end
end

function interface.count_queue(queue)
    queue = queue or 'nano_queue'
    if storage[queue] then
        local a, b = Queue.count(storage[queue])
        game.print('В очереди:' .. a .. ' Хешировано:' .. b)
    end
end

return interface
