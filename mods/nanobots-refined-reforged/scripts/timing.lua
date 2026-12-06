local events = require('scripts/events')
local config = require('config')

local nanobots_auto_mode = settings.startup["nanobots-auto"].value

-- ----Local function forward declarations---- --
local is_connected_player_ready

--[[ EVENTS --]]
-- The Tick Handler
--- @param event on_tick
local function poll_players(event)
    local tick = event.tick
    -- every read of game.connected_players builds a new array: read it once per tick
    local players = game.connected_players
    if not players[1] then return end

    --queue tasks must process every tick
    if nanobots_auto_mode then
        NanobotsAuto.process_queue_tasks(tick, players)
    end

    -- Poll one player per slot. connected_players is a dense array; wrap without wasting a slot.
    if tick % math.max(1, math.floor(config.POLL_RATE / #players)) == 0 then
        local index = (storage._last_player or 0) % #players + 1
        local player = players[index]
        if is_connected_player_ready(player) then
            ArmorMods.prepare_chips(player)

            if nanobots_auto_mode then
                NanobotsAuto.fill_player_queue(player, tick)
            end
        end
        storage._last_player = index
    end
end
events.on(defines.events.on_tick, poll_players)

-- Reset last player when players join or leave
local function players_changed()
    storage._last_player = nil
end
events.on({ defines.events.on_player_joined_game, defines.events.on_player_left_game }, players_changed)

-- ----Local functions---- --

is_connected_player_ready = function(player)
    return player and player.character
    
    --AFK check? It was annoying (but work-around-able) for riding belts
    --And it probably saves some processing power on large servers...?
    --Eh.
end
