-- Earliest job at the tail: common short timers do not shift the whole debris
-- schedule at every dispatch. Equal ticks keep their original FIFO order.
local M = {}
local INTERVAL = 30
local handlers = {}
local run
local registered = false

local function subscribe(needed)
    if needed == registered then return end
    script.on_nth_tick(INTERVAL, needed and run or nil)
    registered = needed
end

local function queue()
    return storage.bnl and storage.bnl.queue
end

-- Only called by mutating operations. Older saves have a dense ascending list;
-- on_load merely reattaches the handler, without touching saved jobs.
local function tail_queue()
    local s = storage.bnl
    local q = s.queue
    if not s.queue_tail then
        local n = #q
        for i = 1, math.floor(n / 2) do
            local j = n + 1 - i
            q[i], q[j] = q[j], q[i]
        end
        s.queue_tail = true
    end
    return q
end

function M.handler(kind, fn)
    handlers[kind] = fn
end

function M.due(tick)
    return math.ceil(tick / INTERVAL) * INTERVAL
end

function M.at(tick, kind, data)
    local q = tail_queue()
    local job = {tick = tick, kind = kind, data = data}
    local low, high = 1, #q + 1
    while low < high do
        local mid = math.floor((low + high) / 2)
        if q[mid].tick > tick then low = mid + 1 else high = mid end
    end
    table.insert(q, low, job)
    subscribe(true)
    return job
end

function M.after(delay, kind, data)
    return M.at(game.tick + math.max(1, math.floor(delay)), kind, data)
end

-- Accept one kind or a set of kinds. Compact once, in the queue's current
-- order (also valid before an older save's first tail_queue conversion).
function M.cancel(kind, match)
    local q = queue()
    if not q then return end
    local kinds = type(kind) == "table" and kind
    local n, kept, first = #q, 0, nil
    for i = 1, n do
        local job = q[i]
        local selected = job.kind == kind or (kinds and kinds[job.kind])
        if not selected or (match and not match(job.data)) then
            kept = kept + 1
            if kept ~= i then q[kept] = job end
        elseif not first or job.tick < first then
            first = job.tick
        end
    end
    for i = kept + 1, n do q[i] = nil end
    if kept == 0 then subscribe(false) end
    return first
end

-- A clear keeps the surface index, not its announced landing sites. Extract
-- first: recovery may enqueue new work and must not mutate a queue mid-pass.
function M.take_surface(index, kinds)
    local q, removed = queue(), {}
    if not q then return removed end
    local kept = 0
    for i = 1, #q do
        local job = q[i]
        if kinds[job.kind] and job.data and job.data.surface == index then
            removed[#removed + 1] = job
        else
            kept = kept + 1
            if kept ~= i then q[kept] = job end
        end
    end
    for i = #q, kept + 1, -1 do q[i] = nil end
    if kept == 0 then subscribe(false) end
    return removed
end

function M.has(kind)
    for _, job in ipairs(queue() or {}) do
        if job.kind == kind then return true end
    end
    return false
end

run = function(event)
    local q = tail_queue()
    local now = event.tick
    while q[#q] and q[#q].tick <= now do
        local job = q[#q]
        q[#q] = nil
        local fn = handlers[job.kind]
        if fn then
            fn(job.data, now)
        else
            log("zzzparanoidal-start-bnl: no handler for job " .. tostring(job.kind))
        end
    end
    subscribe(#q > 0)
end

function M.on_load()
    local q = queue()
    subscribe(q ~= nil and q[1] ~= nil)
end

M.on_init = M.on_load
return M
