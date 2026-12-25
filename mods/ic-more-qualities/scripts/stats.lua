-- Per-force counters of the quality-control panel. Only counts what the mod's own handlers
-- processed; this is not a statistic of the whole factory.
local M = {}

function M.add(force_index, key, amount)
    if not storage or not force_index then return end
    local root = storage.ic_stats
    if not root then
        root = {}
        storage.ic_stats = root
    end
    local counters = root[force_index]
    if not counters then
        counters = {}
        root[force_index] = counters
    end
    counters[key] = (counters[key] or 0) + (amount or 1)
end

function M.retire(index)
    if storage.ic_stats then storage.ic_stats[index] = nil end
end

-- Force indices are reusable. Lab experiments must not enter the real
-- factory's history when Blueprint Sandboxes retires a temporary force.
function M.merged(event)
    local source, target = event.source_index, event.destination
    local counters = storage.ic_stats and storage.ic_stats[source]
    if not counters then return end
    M.retire(source)
    if event.source_name:sub(1, 8) == "bpsb-sb-" or target.name:sub(1, 8) == "bpsb-sb-" then return end
    for key, amount in pairs(counters) do M.add(target.index, key, amount) end
end

function M.get(force_index)
    local root = storage and storage.ic_stats
    return root and root[force_index] or {}
end

return M
