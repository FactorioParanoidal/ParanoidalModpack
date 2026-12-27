-- Tick budgets count queue entries, not successful drawings. A removed belt
-- therefore cannot turn a small allowance into an unbounded invalid-entity scan.
local budget = {}
local floor = math.floor

-- A slice can finish a job and remove it from active. Keep an immutable
-- snapshot for this tick, and reuse it only if the next tick has the same
-- keys. Local numeric indices only: a reload simply rebuilds the order.
local sorted
local function participants_for(active, count)
    if sorted and #sorted == count then
        local i = 1
        while i <= count and active[sorted[i]] ~= nil do i = i + 1 end
        if i > count then return sorted end
    end
    local indices = {}
    for index in pairs(active) do indices[#indices + 1] = index end
    table.sort(indices)
    sorted = indices
    return indices
end

function budget.draw(active, maximum, run)
    local count = table_size(active)
    if count == 0 then return end
    if count == 1 then
        local index = next(active)
        storage.bv_last_slice = index
        run(index, maximum)
        return
    end
    local participants = participants_for(active, count)
    local last = storage.bv_last_slice or 0
    local first = 1
    for n, index in ipairs(participants) do
        if index > last then first = n; break end
    end
    local base, extra = floor(maximum / count), maximum % count
    for offset = 0, count - 1 do
        local allowance = base + (offset < extra and 1 or 0)
        if allowance == 0 then break end
        local index = participants[(first + offset - 1) % count + 1]
        if offset < extra or extra == 0 then storage.bv_last_slice = index end
        run(index, allowance)
    end
end

function budget.erase(queue, maximum)
    -- Current render lists are dense arrays. Legacy saves may instead have
    -- render IDs as keys; drain these without assuming a contiguous prefix.
    for renders in pairs(queue) do
        if maximum <= 0 then break end
        local n = #renders
        while maximum > 0 and n > 0 and renders[n] do
            local render = renders[n]
            if render.valid then render.destroy() end
            renders[n] = nil
            n, maximum = n - 1, maximum - 1
        end
        if maximum > 0 then
            for key, render in pairs(renders) do
                if render.valid then render.destroy() end
                renders[key] = nil
                maximum = maximum - 1
                if maximum <= 0 then break end
            end
        end
        if not next(renders) then queue[renders] = nil end
    end
end

return budget
