local _nth_tick = {}

---@alias NthTickEvent { handler_name: string, metadata: table }

---@param tick MapTick
local function register_nth_tick_handler(tick)
    script.on_nth_tick(tick, function(nth_tick_data)
        if nth_tick_data.tick == 0 then return end
        local event_data = storage.nth_tick_events[tick]
        if not event_data then script.on_nth_tick(tick, nil); return end
        if nth_tick_data.tick < tick then return end

        -- Saved callbacks can outlive a player (including callbacks queued by an older version).
        local index = event_data.metadata.player_index
        local player = index and game.get_player(index)
        if not index or (player and player.valid and storage.players[index]) then
            local handler = GLOBAL_HANDLERS[event_data.handler_name]
            if handler then handler(event_data.metadata) end
        end
        if storage.nth_tick_events[tick] == event_data then _nth_tick.cancel(tick) end
    end)
end


---@param desired_tick MapTick
---@param handler_name string
---@param metadata table
---@return MapTick
function _nth_tick.register(desired_tick, handler_name, metadata)
    -- on_nth_tick is periodic. If this tick's dispatch has already happened,
    -- registering it would delay the callback by an entire map age (or use 0).
    local actual_tick = math.max(game.tick + 1, desired_tick)
    -- Search until the next free nth_tick is found
    while (storage.nth_tick_events[actual_tick] ~= nil) do
        actual_tick = actual_tick + 1
    end

    storage.nth_tick_events[actual_tick] = {handler_name=handler_name, metadata=metadata}
    register_nth_tick_handler(actual_tick)

    return actual_tick  -- let caller know which tick they actually got
end

---@param tick MapTick
function _nth_tick.cancel(tick)
    if not tick or not storage.nth_tick_events[tick] then return end
    script.on_nth_tick(tick, nil)
    storage.nth_tick_events[tick] = nil
end

---@param player_index PlayerIndex
function _nth_tick.cancel_player(player_index)
    for tick, event_data in pairs(storage.nth_tick_events) do
        if event_data.metadata.player_index == player_index then _nth_tick.cancel(tick) end
    end
end

function _nth_tick.register_all()
    if not storage.nth_tick_events then return end
    for tick, _ in pairs(storage.nth_tick_events) do
        register_nth_tick_handler(tick)
    end
end

return _nth_tick
