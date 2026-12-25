local Event = require '__mferrari_lib__/stdlib/event/event'
require '__mferrari_lib__/stdlib/time'
local clock = {_last_change = {}}
Event.Time = clock
local day = 24 * 60
local weather = remote.interfaces.MoWeather
local use_weather = weather and weather.getdaytime

-- MoWeather and EvoGUI use midnight as the origin; Factorio uses noon.
function clock.get_day_time(id)
    if use_weather then return remote.call('MoWeather', 'getdaytime', id) end
    return game.get_surface(id).daytime + 0.5
end

-- Retain event allocation order for existing consumers.
for _, name in ipairs({'midday','midnight','sunrise','sunset','hourly','minutely','daily'}) do
    clock[name] = script.generate_event_name()
end
local landmarks = {[0] = clock.midnight, [265] = clock.sunrise, [720] = clock.midday, [1160] = clock.sunset}
local function notify(id, surface)
    if surface.valid then script.raise_event(id, {surface = surface}) end
end

local function tick_surface(surface, last)
    local index = surface.index
    local time
    if use_weather then time = clock.get_day_time(index) else time = surface.daytime + 0.5 end
    local minute = math.floor(time % 1 * day)
    local previous = last[index]
    if previous == minute then return end
    last[index] = minute
    local elapsed = previous and (minute - previous) % day or 1
    -- Include boundaries crossed by accelerated days. A script setting the
    -- clock manually must not generate a day's worth of historical events.
    if elapsed > 1 and elapsed > math.ceil(day / math.max(1, surface.ticks_per_day)) then elapsed = 1 end
    notify(clock.minutely, surface)
    for offset = elapsed - 1, 0, -1 do
        local crossed = (minute - offset) % day
        if crossed % 60 == 0 then notify(clock.hourly, surface) end
        if crossed == 0 then notify(clock.daily, surface) end
        local event = landmarks[crossed]
        if event then notify(event, surface) end
    end
end

Event.register(defines.events.on_tick, function()
    -- A purely local minute cache would fire extra events for a joining peer.
    local last = storage._stdlib_surface_minutes
    if not last then last = {}; storage._stdlib_surface_minutes = last end
    clock._last_change = last
    for _, surface in pairs(game.surfaces) do tick_surface(surface, last) end
end)
Event.register(defines.events.on_surface_deleted, function(event)
    local last = storage._stdlib_surface_minutes
    if last then last[event.surface_index] = nil end
end)
return clock
