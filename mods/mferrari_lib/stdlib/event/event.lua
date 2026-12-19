require '__mferrari_lib__/stdlib/core'
local Game = require '__mferrari_lib__/stdlib/game'
Event = {_registry = {}, core_events = {init = -1, load = -2, configuration_changed = -3}}
local Event = Event
local core = Event.core_events

local function initialize() Event.dispatch{name = core.init, tick = game.tick} end
local function load_state() Event.dispatch{name = core.load, tick = -1} end
local function change(data) Event.dispatch{name = core.configuration_changed, tick = game.tick, data = data} end

local function subscribe(id, enabled)
    if id == core.init then script.on_init(enabled and initialize or nil)
    elseif id == core.load then script.on_load(enabled and load_state or nil)
    elseif id == core.configuration_changed then script.on_configuration_changed(enabled and change or nil)
    else script.on_event(id, enabled and Event.dispatch or nil) end
end

function core._register(id) subscribe(id, true) end

-- Copy on subscription changes, not on dispatch. A callback can remove itself
-- or register another handler without skipping its neighbour in this event.
local function replace(id, handler, remove)
    fail_if_missing(id, 'missing event id')
    local previous = Event._registry[id]
    if not previous and (remove or not handler) then return end
    local next_list = {}
    if handler then
        if previous then
            for i = 1, #previous do
                local fn = previous[i]
                if not remove or fn ~= handler then next_list[#next_list + 1] = fn end
            end
        end
        if not remove then next_list[#next_list + 1] = handler end
    end
    if #next_list == 0 then
        Event._registry[id] = nil
        subscribe(id, false)
    else
        if not previous then subscribe(id, true) end
        Event._registry[id] = next_list
    end
end

local function modify(event, handler, remove)
    fail_if_missing(event, 'missing event argument')
    if type(event) == 'table' then
        for _, id in pairs(event) do replace(id, handler, remove) end
    else replace(event, handler, remove) end
    return Event
end

function Event.register(event, handler) return modify(event, handler, false) end
function Event.remove(event, handler)
    fail_if_missing(handler, 'missing handler argument')
    return modify(event, handler, true)
end

function Event.dispatch(event)
    fail_if_missing(event, 'missing event argument')
    local handlers = Event._registry[event.input_name or event.name]
    if not handlers then return end
    local previous = rawget(event, '_handler')
    for i = 1, #handlers do
        local handler = handlers[i]
        rawset(event, '_handler', handler)
        local success, stop = pcall(handler, event)
        rawset(event, '_handler', previous)
        if not success then
            if not game or Game.print_all(tostring(stop)) == 0 then error(stop, 0) end
            return
        end
        if stop then return end
    end
end

return Event
