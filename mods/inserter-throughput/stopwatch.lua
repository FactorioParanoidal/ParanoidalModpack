local lib = require('lib')
local floor = math.floor
local cycles = 6

-- Keep the state numbers and timestamps of watches already in storage.
local COLLECT, CARRY, WAIT_SPACE, DEPOSIT, RETURN, WAIT_ITEM = 1, 2, 3, 4, 5, 6

local function new(inserter)
    local times = {}
    for i = COLLECT, WAIT_ITEM do times[i] = {} end
    local stack = inserter.held_stack
    return {
        inserter = inserter, cycle = 0, state = WAIT_ITEM,
        item_count = stack.valid_for_read and stack.count or 0,
        timestamps = times, counts = {},
        hand_size = lib.get_stack_size(inserter, inserter.prototype),
    }
end

local function at_pickup(inserter, pos)
    local pick, target = inserter.pickup_position, inserter.pickup_target
    if target and lib.beltlike[target.type] then
        return floor(pos.x) == floor(pick.x) and floor(pos.y) == floor(pick.y)
    end
    return pos.x == pick.x and pos.y == pick.y
end

local function tick(watch, tick)
    local inserter, previous = watch.inserter, watch.item_count
    local stack = inserter.held_stack
    local count = stack.valid_for_read and stack.count or 0
    local changed, pos = count ~= previous, nil
    watch.item_count = count
    -- A fast arm can finish several phases in one tick. In particular, a
    -- decrease is a deposit even when both customised endpoints share a tile.
    while true do
        local state = watch.state
        if state == WAIT_ITEM then
            if count == 0 or previous ~= 0 then break end
            watch.cycle = watch.cycle + 1
            state = COLLECT
            watch.counts[watch.cycle] = count
        elseif state == COLLECT then
            if count >= previous then
                pos = pos or inserter.held_stack_position
                if at_pickup(inserter, pos) then break end
            end
            state = CARRY
        elseif state == CARRY then
            if count >= previous then
                pos = pos or inserter.held_stack_position
                local drop = inserter.drop_position
                if pos.x ~= drop.x or pos.y ~= drop.y then break end
            end
            state = WAIT_SPACE
        elseif state == WAIT_SPACE then
            if count >= previous then break end
            state = DEPOSIT
        elseif state == DEPOSIT then
            if count ~= 0 then break end
            state = RETURN
        else -- RETURN
            if count == 0 or previous ~= 0 then
                pos = pos or inserter.held_stack_position
                local pick = inserter.pickup_position
                if pos.x ~= pick.x or pos.y ~= pick.y then break end
            end
            state = WAIT_ITEM
        end
        watch.timestamps[state][watch.cycle] = tick
        watch.state, changed = state, true
        if watch.cycle > cycles then return true, true end
    end
    if watch.cycle > 0 then
        local i = watch.cycle
        watch.counts[i] = math.max(watch.counts[i] or 0, previous, count)
    end
    return false, changed
end

local function result(watch)
    local times, counts = watch.timestamps, watch.counts
    local elapsed = times[COLLECT][cycles + 1] - times[COLLECT][1]
    local capacity = lib.get_stack_size(watch.inserter, watch.inserter.prototype)
    local stable = not watch.hand_size or watch.hand_size == capacity
    local items = 0
    for i = 1, cycles do
        items = items + counts[i]
        if counts[i] ~= capacity then stable = false end
    end
    -- Durations still diagnose uneven motion and waiting. Elapsed time itself
    -- is just the difference between the seventh and first pickup timestamps.
    for state = COLLECT, WAIT_ITEM do
        local starts = times[state]
        local ends = times[state + 1] or times[COLLECT]
        local offset = state == WAIT_ITEM and 1 or 0
        local first = ends[1 + offset] - starts[1]
        if (state == WAIT_ITEM or state == WAIT_SPACE) and first > 0 then stable = false end
        for i = 2, cycles do
            if ends[i + offset] - starts[i] ~= first then stable = false; break end
        end
    end
    return {throughput = items * 60 / elapsed, stable = stable, items = items, ticks = elapsed}
end

return {new = new, tick = tick, get_throughput = result}
