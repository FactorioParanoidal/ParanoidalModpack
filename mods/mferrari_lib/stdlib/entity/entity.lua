require '__mferrari_lib__/stdlib/core'
require '__mferrari_lib__/stdlib/surface'
Entity = {}
local Entity = Entity

-- Runtime boxes already include rotation and the world-space translation.
function Entity.to_selection_area(entity) return entity.selection_box end
function Entity.to_collision_area(entity) return entity.bounding_box end

local function read_property(object, key) return object[key] end
function Entity.has(entity, field)
    fail_if_missing(entity, 'missing entity argument')
    fail_if_missing(field, 'missing field name argument')
    local readable = pcall(read_property, entity, field)
    return readable
end

function Entity._are_equal(a, b)
    if a == b then return true end
    if type(a) == 'table' and type(a.equals) == 'function' then return a.equals(b) end
    return false
end

local function prune(values, name)
    local entries = values[name]
    if not entries then return end
    local out = 0
    for i = 1, #entries do
        local item = entries[i]
        if item.entity.valid and item.data ~= nil then
            out = out + 1
            entries[out] = item
        end
    end
    for i = #entries, out + 1, -1 do entries[i] = nil end
    if out == 0 then values[name] = nil; return end
    return entries
end

local function destroyed(event)
    local registrations = storage._stdlib_entities
    local key = registrations and registrations[event.registration_number]
    if key == nil then return end
    registrations[event.registration_number] = nil
    local values = storage._entity_data
    if not values then return end
    if type(key) == 'number' then values[key] = nil else prune(values, key) end
end

if script then
    local Event = require '__mferrari_lib__/stdlib/event/event'
    Event.register(defines.events.on_object_destroyed, destroyed)
end

local function watch(entity, key)
    if type(entity) ~= 'userdata' or entity.object_name ~= 'LuaEntity' then return end
    local registrations = storage._stdlib_entities
    if not registrations then registrations = {}; storage._stdlib_entities = registrations end
    local registration = script.register_on_object_destroyed(entity)
    registrations[registration] = key
end

function Entity.get_data(entity)
    fail_if_missing(entity, 'missing entity argument')
    local values = storage._entity_data
    if not values or not entity.valid then return end
    local unit = entity.unit_number
    if unit then return values[unit] end
    local entries = values[entity.name]
    if entries then
        for i = 1, #entries do
            local item = entries[i]
            if item.entity.valid and Entity._are_equal(item.entity, entity) then return item.data end
        end
    end
end

--- nil deletes, false is a stored value. Retain the numeric and name-based
-- storage layouts; old, unregistered objects are adopted when next written.
function Entity.set_data(entity, value)
    fail_if_missing(entity, 'missing entity argument')
    if not entity.valid then return end
    local values = storage._entity_data
    if not values then
        if value == nil then return end
        values = {}; storage._entity_data = values
    end
    local unit = entity.unit_number
    if unit then
        local previous = values[unit]
        if value ~= nil or previous ~= nil then watch(entity, value ~= nil and unit or nil) end
        values[unit] = value
        return previous
    end
    local name = entity.name
    local entries = prune(values, name)
    if entries then
        for i = 1, #entries do
            local item = entries[i]
            if Entity._are_equal(item.entity, entity) then
                local previous = item.data
                if value == nil then
                    table.remove(entries, i)
                    if not next(entries) then values[name] = nil end
                    watch(entity, nil)
                else
                    item.data = value
                    watch(entity, name)
                end
                return previous
            end
        end
    end
    if value ~= nil then
        if not entries then entries = {}; values[name] = entries end
        entries[#entries + 1] = {entity = entity, data = value}
        watch(entity, name)
    end
end

function Entity.set_frozen(entity, mode)
    fail_if_missing(entity, 'missing entity argument')
    entity.disabled_by_script = mode ~= false
    entity.operable, entity.rotatable = mode == false, mode == false
    return entity
end

function Entity.set_indestructible(entity, mode)
    fail_if_missing(entity, 'missing entity argument')
    entity.minable_flag, entity.destructible = mode == false, mode == false
    return entity
end

return Entity
