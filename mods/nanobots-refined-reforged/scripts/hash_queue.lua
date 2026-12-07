
local paranoidal_debug = require('paranoidal-debug-chat')

local Queue = {}

function Queue.key(target)
    local kind = target.object_name
    if kind == 'LuaEntity' and target.unit_number then return target.unit_number end
    local pos = target.position
    return kind .. ':' .. target.surface.index .. ':' .. target.name .. ':' .. pos.x .. ':' .. pos.y
end

function Queue.new(t)
    if t and t._hash then
        return setmetatable(t, Queue.mt)
    else
        return setmetatable({_hash = {}, _keys = true}, Queue.mt)
    end
end

-- Older saves keep their tasks and order. Re-key at first use, outside on_load.
function Queue.prepare(t)
    if t._keys then return end
    t._hash = {}
    if t.active then
        for i = t.next, t.last do
            local data = t[i]
            if data then
                data.hash = data.entity.valid and Queue.key(data.entity) or false
                if data.hash then t._hash[data.hash] = true end
            end
        end
    end
    t._keys = true
end

--- Number of queued tasks, O(1). Used on every queued target, so it must not walk the queue.
--- (Queue.count used the globals `active`/`last`/`next`, always reported 0, and the queue was never capped.)
function Queue.length(t)
    if not t.active then
        return 0
    end
    return t.last - t.next + 1
end

function Queue.count(t)
    return Queue.length(t), table_size(t._hash)
end

--- Drop every queued task at once
function Queue.clear(t)
    if t.active then
        for i = t.next, t.last do
            t[i] = nil
        end
    end
    t._hash, t._keys = {}, true
    t.active = false
end

function Queue.insert(t, data, key)
    Queue.prepare(t)
    key = key or Queue.key(data.entity)
    if t._hash[key] then return t end
    data.hash = key
    t._hash[key] = true

    if not t.active then
        t.active = true
        t.last = 0
        t.next = 1
    end
    
    t.last = t.last + 1
    t[t.last] = data

    return t
end

--Executes the next action in the queue
function Queue.execute(t)
    Queue.prepare(t)
    local data = t[t.next]
    
    if not data then
        paranoidal_debug.print("Ошибка Nanobots: задача очереди отсутствует")
        return false
    end

    -- Take the task out before running it: an action may queue its target again, and clearing
    -- the hash afterwards used to wipe the hash of that new entry.
    if data.hash then t._hash[data.hash] = nil end
    t[t.next] = nil
    t.next = t.next + 1
    if t.next > t.last then
        t.active = false
    end

    if Queue[data.action] then
        return Queue[data.action](data)
    end
    return false
end

Queue.mt = {__index = Queue, __call = nil}
local mt = {
    __call = function(_, ...)
        return Queue.new(...)
    end
}

return setmetatable(Queue, mt)
