local events = require('scripts/events')
local config = require('config')
local auto = settings.startup['nanobots-auto'].value and NanobotsAuto

local players, active, interval

-- Only joins/leaves change the connected roster. Rebuild lazily after load as well:
-- game is not available in on_load, and single-player load needn't raise a join.
local function refresh_roster()
    players = game.connected_players
    interval = math.max(1, math.floor(config.POLL_RATE / math.max(1, #players)))
    active = {}
    if auto then
        for slot, player in ipairs(players) do
            if auto.has_work(player) then active[#active + 1] = slot end
        end
    end
end

local function track(slot)
    -- Keep connected-player order when actions compete for the same target.
    for i, current in ipairs(active) do
        if current == slot then return end
        if current > slot then
            table.insert(active, i, slot)
            return
        end
    end
    active[#active + 1] = slot
end

local function poll_players(event)
    if not players then refresh_roster() end
    if not players[1] then return end

    local tick = event.tick
    if auto and active[1] then
        local i = 1
        while active[i] do
            local player = players[active[i]]
            local keep = player and player.valid and auto.process_player(player, tick)
            if not players then return end
            if keep then i = i + 1 else table.remove(active, i) end
        end
    end

    if tick % interval ~= 0 then return end
    local slot = (storage._last_player or 0) % #players + 1
    local player = players[slot]
    if not (player and player.valid) then players = nil; return end
    local character = player.character
    if character and character.valid then
        ArmorMods.prepare_chips(player, character)
        if not players or not player.valid then return end
        if auto and player.character == character and character.valid then
            auto.fill_player_queue(player)
            if not players then return end
            if auto.has_work(player) then track(slot) end
        end
    end
    storage._last_player = slot
end
events.on(defines.events.on_tick, poll_players)

local function invalidate_roster()
    players = nil
end

events.on('on_init', invalidate_roster)
events.on('on_configuration_changed', invalidate_roster)
events.on({defines.events.on_player_joined_game, defines.events.on_player_left_game, defines.events.on_player_removed}, function()
    invalidate_roster()
    storage._last_player = nil
end)
