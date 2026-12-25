-- One pass over a force's pending goals. Appended successors are eligible in this same pass.
-- No transient index, function or GUI reference is kept in the save.
local flib_table = require("__flib__.table")
local schema = require("milestones.schema")
local identity = require("milestones.identity")
local LIMIT = 256
local M = {}

local function before(a, b)
    local at, bt = a.completion_tick, b.completion_tick
    if at ~= bt then return bt == nil or (at ~= nil and at < bt) end
    if a.sort_index ~= b.sort_index then return a.sort_index < b.sort_index end
    local ai, bi = a.sequence or 0, b.sequence or 0
    if ai ~= bi then return ai < bi end
    return (a.id or 0) < (b.id or 0)
end

function M.sort(list)
    table.sort(list, before)
end

-- A second configured row (even for the same item, quality and group) owns a different chain.
-- Only a reset of *this* chain can already have its own successor at this quantity.
local function index_chains(own)
    local chains = {}
    for _, group in pairs(own.milestones_by_group) do
        for _, row in ipairs(group) do
            if row.next then
                local index = row.sort_index
                local quantities = chains[index] or {}
                quantities[row.quantity] = true
                chains[index] = quantities
            end
        end
    end
    return chains
end

function M.successor(force_name, row, chains)
    local quantity = schema.next_quantity(row.quantity, row.next)
    if not quantity or row.type == "technology" and quantity % 1 ~= 0 then
        local force = game.forces[force_name]
        if force then force.print({"", {"milestones.message_invalid_next"}, tostring(row.next)}) end
        return nil
    end
    if chains then
        local quantities = chains[row.sort_index]
        if quantities[quantity] then return nil end
        quantities[quantity] = true
    end
    local next_row = flib_table.deep_copy(row)
    next_row.quantity = quantity
    next_row.sequence = (row.sequence or 0) + 1
    next_row.lower_bound_tick, next_row.completion_tick = nil, nil
    next_row.hidden, next_row.id = nil, nil
    -- Preset reconciliation assigns IDs after restoring saved identities.
    if chains then identity.assign(storage.forces[force_name], next_row) end
    return next_row
end

-- resolve(row) -> upper, lower; a nil upper keeps the row pending. Notify only after the
-- arrays are consistent: a custom event listener can itself cause a research/force event.
function M.run(force, own, resolve, notify, limit)
    local pending, complete = own.incomplete_milestones, own.complete_milestones
    local first = #complete + 1
    local read, write, reached = 1, 1, 0
    local dirty, chains
    limit = limit or LIMIT
    while read <= #pending and reached < limit do
        local row = pending[read]
        local upper, lower = resolve(row)
        if upper ~= nil then
            local group = own.milestones_by_group[row.group]
            if row.next then
                chains = chains or index_chains(own)
                local successor = M.successor(force.name, row, chains)
                if successor then
                    pending[#pending + 1] = successor
                    group[#group + 1] = successor
                end
            end
            row.completion_tick, row.lower_bound_tick = upper, lower
            complete[#complete + 1] = row
            dirty = dirty or {}
            dirty[row.group] = group
            reached = reached + 1
        else
            if write ~= read then pending[write] = row end
            write = write + 1
        end
        read = read + 1
    end
    local deferred = read <= #pending
    if not dirty then return false, deferred end
    for i = read, #pending do
        pending[write] = pending[i]
        write = write + 1
    end
    for i = #pending, write, -1 do pending[i] = nil end
    for _, group in pairs(dirty) do M.sort(group) end
    if notify then
        -- Keep the original notification order even if a listener reorders the history.
        local batch = {}
        for i = first, #complete do batch[#batch + 1] = complete[i] end
        for _, row in ipairs(batch) do
            if not force.valid or storage.forces[force.name] ~= own then break end
            notify(force, row)
        end
    end
    return true, deferred
end

return M
