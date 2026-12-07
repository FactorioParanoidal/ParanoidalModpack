
local function NtoZ_c(x, y)
    return (x >= 0 and x or (-0.5 - x)), (y >= 0 and y or (-0.5 - y))
end

local function cantorPair_v7(pos)
    local x, y = NtoZ_c(math.floor(pos.x), math.floor(pos.y))
    local s = x + y
    local h = s * (s + 0.5) + x
    return h + h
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
    local index = data.entity.unit_number or cantorPair_v7(data.entity.position)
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
    local index = entity.unit_number or cantorPair_v7(entity.position)
    return t._hash[index]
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
    local discarded = false
    for when in pairs(t) do
        if type(when) == 'number' and when < tick then
            t[when] = nil
            discarded = true
        end
    end
    if not discarded then return end
    t._hash, t._n = {}, 0
    for when, bucket in pairs(t) do
        if type(when) == 'number' then
            t._n = t._n + 1
            for _, data in ipairs(bucket) do
                local index, key = data.hash, data.queue_key or data.action
                local hash = t._hash[index] or {}
                hash[key] = key
                t._hash[index] = hash
            end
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
