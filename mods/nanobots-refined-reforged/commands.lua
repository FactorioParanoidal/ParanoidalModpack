local interface = require('interface')

return function(event)
    -- A server-console invocation has no player_index. A stale player index
    -- is not a console invocation and must not bypass the admin check.
    local player = event.player_index and game.get_player(event.player_index)
    if event.player_index and not (player and player.admin) then return end
    local command, queue, extra = (event.parameter or ''):match('^%s*(%S+)%s*(%S*)%s*(.-)%s*$')
    if extra == '' then
        if command == 'reset' and queue == 'mod' then return interface.reset_mod(true) end
        if command == 'reset' and interface.queue_resets[queue] then return interface.reset_queue(queue) end
        if command == 'count' then
            if queue == '' then return interface.count_queue() end
            if queue == 'cell_queue' or queue == 'nano_queue' then return interface.count_queue(queue) end
        end
    end
    if player then player.print({'nanobots.command-help'}) else rcon.print('count [cell_queue|nano_queue] | reset mod|cell_queue|nano_queue') end
end
