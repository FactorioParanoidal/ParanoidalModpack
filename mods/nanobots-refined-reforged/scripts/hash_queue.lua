-- Bounded FIFO. Keep the saved array layout; the hash indexes live work only.
local Queue = {}
local KEY_VERSION = 2

function Queue.key(target, pos)
    local kind = target.object_name
    local unit = kind == 'LuaEntity' and target.unit_number
    if unit then return unit end
    pos = pos or target.position
    return kind .. ':' .. target.surface.index .. ':' .. target.name .. ':' .. pos.x .. ':' .. pos.y
end

function Queue.new(t)
    return setmetatable(t and t._hash and t or {_hash={}, _keys=KEY_VERSION}, Queue.mt)
end

-- Rebuild old hashes on first use, outside on_load. Retain the earliest valid
-- task for each target; otherwise popping a duplicate would unmark its sibling.
function Queue.prepare(t)
    if t._keys == KEY_VERSION then return end
    local hash, n = {}, 0
    if t.active then
        for i = t.next, t.last do
            local data = t[i]
            t[i] = nil
            local entity = data and data.entity
            if entity and entity.valid then
                local key = Queue.key(entity)
                if not hash[key] then
                    n = n + 1
                    data.hash, hash[key], t[n] = key, true, data
                end
            end
        end
    end
    t._keys, t._hash, t.next, t.last, t.active = KEY_VERSION, hash, 1, n, n > 0
end

function Queue.length(t)
    Queue.prepare(t)
    return t.active and t.last - t.next + 1 or 0
end

function Queue.count(t)
    return Queue.length(t), table_size(t._hash)
end

function Queue.clear(t)
    if t.active then
        for i = t.next, t.last do t[i] = nil end
    end
    t._hash, t._keys, t.active, t.next, t.last = {}, KEY_VERSION, false, 1, 0
end

function Queue.insert(t, data, key)
    Queue.prepare(t)
    key = key or Queue.key(data.entity)
    if t._hash[key] then return t end
    data.hash, t._hash[key] = key, true
    if not t.active then
        t.active, t.last, t.next = true, 0, 1
    elseif t.next > 256 then
        -- Repeated empty/request tasks can keep a FIFO nonempty indefinitely.
        t._keys = nil
        Queue.prepare(t)
        if t._hash[key] then return t end
        t.active, t._hash[key] = true, true
    end
    t.last = t.last + 1
    t[t.last] = data
    return t
end

function Queue.execute(t)
    Queue.prepare(t)
    if not t.active then return false end
    local data = t[t.next]
    if not data then
        t._keys = nil
        Queue.prepare(t)
        return false
    end
    -- Pop before invoking the action: the same target may have another request.
    t._hash[data.hash], t[t.next] = nil, nil
    t.next = t.next + 1
    t.active = t.next <= t.last
    local handler = (data.action == 'constructor' or data.action == 'leveler') and Queue[data.action]
    return handler and handler(data) or false
end

Queue.mt = {__index = Queue}
return setmetatable(Queue, {__call=function(_, ...) return Queue.new(...) end})
