local Event = require '__mferrari_lib__/stdlib/event/event'
local Game = require '__mferrari_lib__/stdlib/game'
Gui = {Event = {_registry = {}, _dispatch = {}}}
local Gui = Gui
local events = Gui.Event

local function validate(event, pattern)
    fail_if_missing(event, 'missing event argument')
    if type(pattern) ~= 'string' then error('Аргумент gui_element_pattern должен быть строкой', 3) end
end

function events.register(event, pattern, handler)
    validate(event, pattern)
    if not handler then return events.remove(event, pattern) end
    local callbacks = events._registry[event]
    if not callbacks then
        callbacks = {}
        events._registry[event] = callbacks
        Event.register(event, events.dispatch)
        events._dispatch[event] = true
    end
    callbacks[pattern] = handler
    return events
end

function events.dispatch(event)
    local element, callbacks = event.element, events._registry[event.name]
    if not (callbacks and element and element.valid) then return end
    local name, state, text = element.name
    if event.name == defines.events.on_gui_checked_state_changed then state = element.state end
    if event.name == defines.events.on_gui_text_changed then text = element.text end
    for pattern, handler in pairs(callbacks) do
        local match = name:match(pattern)
        if match ~= nil then
            local ok, err = pcall(handler, {tick = event.tick, name = event.name, _handler = handler,
                match = match, element = element, state = state, text = text, player_index = event.player_index, _event = event})
            if not ok and Game.print_all(tostring(err)) == 0 then error(err, 0) end
            if not element.valid then break end
        end
    end
end

function events.remove(event, pattern)
    validate(event, pattern)
    local callbacks = events._registry[event]
    if callbacks then
        callbacks[pattern] = nil
        if not next(callbacks) then
            Event.remove(event, events.dispatch)
            events._registry[event], events._dispatch[event] = nil, nil
        end
    end
    return events
end

local function bind(id)
    return function(pattern, handler)
        events.register(id, pattern, handler)
        return Gui
    end
end
Gui.on_click = bind(defines.events.on_gui_click)
Gui.on_checked_state_changed = bind(defines.events.on_gui_checked_state_changed)
Gui.on_text_changed = bind(defines.events.on_gui_text_changed)
return Gui
