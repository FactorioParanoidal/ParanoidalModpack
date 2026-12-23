
local function owner_key(entity)
    if entity.unit_number then return entity.unit_number end
    local p = entity.position
    return entity.surface_index .. ':' .. entity.name .. ':' .. p.x .. ':' .. p.y
end

local Queue = {}

function Queue.new(t)
    if t and t._hash then
        return setmetatable(t, Queue.mt)
    else
        return setmetatable({_hash = {}}, Queue.mt)
    end
end

function Queue.set_hash(t, data)
    local index = owner_key(data.entity)
    local hash = t._hash
    hash[index] = hash[index] or {}
    local key = data.queue_key or data.action
    hash[index][key] = key
    return index
end

--- Number of queued ticks, kept in `_n`. Counting walked the whole queue, and the roboport
--- interface asks once per cell and signal, which grew quadratically with a large network.
function Queue.length(t)
    local n = t._n
    if n == nil then
        n = 0
        for index in pairs(t) do
            if type(index) == 'number' then
                n = n + 1
            end
        end
        t._n = n
    end
    return n
end

function Queue.count(t)
    local jobs, keys = 0, 0
    for tick, bucket in pairs(t) do
        if type(tick) == 'number' then jobs = jobs + #bucket end
    end
    for _, hash in pairs(t._hash) do keys = keys + table_size(hash) end
    return jobs, keys
end

function Queue.get_hash(t, entity)
    return t._hash[owner_key(entity)]
end

function Queue.insert(t, data, tick, count)
    data.hash = Queue.set_hash(t, data)

    if not t[tick] then
        local n = Queue.length(t)
        t[tick] = {}
        t._n = n + 1
    end
    t[tick][#t[tick] + 1] = data

    return t, count
end

function Queue.next(t, _next_tick, tick_spacing, dont_combine)
    tick_spacing = tick_spacing or 1
    local count = 0
    local tick = (_next_tick and _next_tick >= game.tick and _next_tick) or game.tick
    local next_tick = function(really_dont_combine)
        tick = tick + tick_spacing
        while (dont_combine or really_dont_combine) and t[tick] do
            tick = tick + 1
        end
        count = count + 1
        return tick, count
    end
    local queue_count = function(num)
        count = count + (num or 0)
        return count
    end
    return next_tick, queue_count
end

-- An error in an older save could strand a bucket at a tick that will never recur.
function Queue.discard_elapsed(t, tick)
    t._hash, t._n = {}, 0
    for when, bucket in pairs(t) do
        if type(when) == 'number' then
            if when >= tick then
                for i = #bucket, 1, -1 do
                    local data = bucket[i]
                    -- Old scan results do not identify their authorising interface.
                    -- They can be rediscovered by a fresh sector scan.
                    if data.port and data.port.valid and data.program and data.program.valid and data.entity and data.entity.valid then
                        data.hash = Queue.set_hash(t, data)
                    else table.remove(bucket, i) end
                end
            end
            if when < tick or not bucket[1] then t[when] = nil else t._n = t._n + 1 end
        end
    end
end

function Queue.execute(t, event, report_error)
    local tick = event.tick
    local bucket = t[tick]
    if not bucket then return end
    t._n = Queue.length(t) - 1
    t[tick] = nil
    local errors
    for _, data in ipairs(bucket) do
        local index = data.hash
        local hash = t._hash[index]
        if hash then
            hash[data.queue_key or data.action] = nil
            if next(hash) == nil then t._hash[index] = nil end
        end
        local run = Queue[data.action]
        if run then
            local ok, err = pcall(run, data)
            if not ok then
                errors = errors or {}
                errors[#errors + 1] = tostring(err)
            end
        end
    end
    if errors then report_error(table.concat(errors, '\n')) end
end

Queue.mt = {__index = Queue, __call = nil}
local mt = {
    __call = function(_, ...)
        return Queue.new(...)
    end
}

return setmetatable(Queue, mt)
