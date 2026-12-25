-- Missing prototypes cannot be queried through LuaFlowStatistics. Keep the affected
-- chains out of the active lists without losing measured times to a temporary mod removal.
local flib_table = require("__flib__.table")
local M = {}

local function archive(own)
    local held = own and own.unavailable
    if held and held.revision == (storage.milestones_revision or 0) then return held.rows end
end

local function save(own, rows)
    own.unavailable = next(rows) and {revision=storage.milestones_revision or 0, rows=rows} or nil
end

local function remember(rows, record)
    local index = record.sort_index
    local chain = rows[index]
    if not chain then chain = {}; rows[index] = chain end
    chain[#chain + 1] = record
end

-- Called before the normal invalid-target cleanup. Active and held records are disjoint
-- after that cleanup. Explicit editor replacements invalidate held row numbers by revision.
function M.reconcile(own)
    local old = archive(own) or {}
    local present, held = {}, {}
    for _, list in ipairs({own.complete_milestones, own.incomplete_milestones}) do
        for _, record in ipairs(list) do
            local index = record.sort_index
            if index then
                present[index] = true
                if not is_valid_milestone(record) then remember(held, record) end
            end
        end
    end
    local group, changed = "Other", false
    for i, row in ipairs(storage.loaded_milestones) do
        if row.type == "group" then
            group = row.name
        elseif row.type ~= "alias" and not present[i] then
            local chain = old[i]
            if is_valid_milestone(row) then
                if not chain then
                    -- An unavailable target may have been filtered at initial load.
                    local root = flib_table.deep_copy(row)
                    root.sort_index, root.sequence, root.group = i, 0, group
                    chain = {root}
                end
                local grouped = own.milestones_by_group[group] or {}
                own.milestones_by_group[group] = grouped
                for _, record in ipairs(chain) do
                    if is_valid_milestone(record) then
                        record.group = group
                        local list = record.completion_tick ~= nil and own.complete_milestones or own.incomplete_milestones
                        list[#list + 1] = record
                        grouped[#grouped + 1] = record
                        changed = true
                    end
                end
            elseif chain then
                held[i] = chain
            end
        end
    end
    save(own, held)
    if changed or next(held) then own.list_revision = (own.list_revision or 0) + 1 end
    return changed
end

-- Active rows are handled by force_merge; preserve this parallel, inactive subset too.
function M.merge(source, destination)
    local incoming = archive(source)
    if not (incoming and destination) then return end
    local rows = archive(destination) or {}
    for index, chain in pairs(incoming) do
        local by_quantity = {}
        for _, record in ipairs(rows[index] or {}) do by_quantity[record.quantity] = record end
        for _, record in ipairs(chain) do
            local existing = by_quantity[record.quantity]
            if not existing then
                record.id = nil -- destination assigns a fresh ID when the prototype returns
                remember(rows, record)
            elseif record.completion_tick ~= nil then
                local lower = record.lower_bound_tick or record.completion_tick
                local upper = record.completion_tick
                if existing.completion_tick ~= nil then
                    lower = math.min(lower, existing.lower_bound_tick or existing.completion_tick)
                    upper = math.min(upper, existing.completion_tick)
                end
                existing.lower_bound_tick, existing.completion_tick = lower < upper and lower or nil, upper
            end
        end
    end
    save(destination, rows)
end

return M
