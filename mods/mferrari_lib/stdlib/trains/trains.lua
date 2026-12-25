-- Public IDs remain the main locomotive's unit number. Engine train IDs are
-- separate and are only used to follow splits, mergers and destruction.
local Event = require '__mferrari_lib__/stdlib/event/event'
local Surface = require '__mferrari_lib__/stdlib/surface'
require '__mferrari_lib__/stdlib/entity/entity'
Trains = {_registry = {}, on_train_id_changed = script.generate_event_name()}
local Trains = Trains

function Trains.get_main_locomotive(train)
    if not (train and train.valid) then return end
    local engines = train.locomotives
    return engines.front_movers[1] or engines.back_movers[1]
end

function Trains.get_train_id(train)
    local engine = Trains.get_main_locomotive(train)
    return engine and engine.unit_number
end

function Trains.find_filtered(filter)
    filter = filter or {}
    local surface = filter.surface or filter.surface_name or 'nauvis'
    local found, seen = {}, {}
    local function add(train)
        if not (train and train.valid) or seen[train.id] then return end
        seen[train.id] = true
        if filter.state ~= nil and train.state ~= filter.state then return end
        local id = Trains.get_train_id(train)
        if id then found[#found + 1] = {train = train, id = id} end
    end
    if filter.name or filter.type or filter.area or filter.force then
        local engines = Surface.find_all_entities{surface = surface, name = filter.name, area = filter.area,
            type = filter.type or 'locomotive', force = filter.force}
        for _, engine in ipairs(engines) do add(engine.train) end
    else
        for _, s in ipairs(Surface.lookup(surface)) do
            for _, train in ipairs(game.train_manager.get_trains{surface = s}) do add(train) end
        end
    end
    return found
end

-- Do not put an entity facade containing a Lua closure into storage.
function Trains.to_entity(train)
    local id = Trains.get_train_id(train)
    if not id then return end
    local name = 'train-'..id
    return {name = name, valid = true, equals = function(other) return other and other.name == name end}
end
function Trains.set_data(train, value)
    local id = Trains.get_train_id(train)
    if not id then return end
    local data = storage._stdlib_train_data
    if not data then
        if value == nil then return end
        data = {}; storage._stdlib_train_data = data
    end
    local previous = data[id]
    data[id] = value
    return previous
end
function Trains.get_data(train)
    local data = storage._stdlib_train_data
    if data then return data[Trains.get_train_id(train)] end
end

local function register(train)
    local main = Trains.get_main_locomotive(train)
    if not main then return end
    local id, engine_id = main.unit_number, train.id
    local number = script.register_on_object_destroyed(train)
    storage._stdlib_train_objects[number] = engine_id
    storage._stdlib_train_main[engine_id] = {id = id, engine = main}
    Trains._registry[id] = train
    return id
end

local function initialize()
    storage._stdlib_train_registry, storage._stdlib_train_main, storage._stdlib_train_objects = {}, {}, {}
    Trains._registry = storage._stdlib_train_registry
    for _, train in ipairs(game.train_manager.get_trains{}) do register(train) end
end

local function changed(old_engine_id, current, new_id)
    if not old_engine_id then return end
    local previous = storage._stdlib_train_main[old_engine_id]
    if not previous or previous.id == new_id then return end
    -- Splitting one train reports the old ID for both products. Only the
    -- part retaining the original engine inherits that locomotive's identity.
    if previous.engine.valid and previous.engine.train ~= current then return end
    local old_id = previous.id
    local old = Trains._registry[old_id]
    if old and old.valid and old ~= current then return end
    Trains._registry[old_id] = nil
    storage._stdlib_train_main[old_engine_id] = nil
    Event.dispatch{name = Trains.on_train_id_changed, old_id = old_id, new_id = new_id, tick = game.tick}
end

function Trains._on_locomotive_changed(event)
    if not event then return initialize() end
    if not (event.train and event.train.valid) then return end
    if not storage._stdlib_train_main then initialize() end
    local id = register(event.train)
    if not id then return end
    changed(event.old_train_id_1, event.train, id)
    changed(event.old_train_id_2, event.train, id)
end

function Trains._on_locomotive_created(engine)
    if not storage._stdlib_train_main then initialize() end
    if engine and engine.valid then register(engine.train) end
end

local function destroyed(event)
    local objects = storage._stdlib_train_objects
    local old_id = objects and objects[event.registration_number]
    if not old_id then return end
    objects[event.registration_number] = nil
    local previous = storage._stdlib_train_main[old_id]
    if not previous then return end
    storage._stdlib_train_main[old_id] = nil
    local train = Trains._registry[previous.id]
    if train and not train.valid then Trains._registry[previous.id] = nil end
end

Event.register(Event.core_events.init, initialize)
Event.register(Event.core_events.load, function() Trains._registry = storage._stdlib_train_registry or {} end)
Event.register(Event.core_events.configuration_changed, function()
    if not storage._stdlib_train_registry then initialize() end
end)
Event.register(defines.events.on_train_created, Trains._on_locomotive_changed)
Event.register(defines.events.on_object_destroyed, destroyed)
return Trains
