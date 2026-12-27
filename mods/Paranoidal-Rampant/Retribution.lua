-- Shared by both AI engines. Every rocket, ion cannon shot and artillery loss
-- fades linearly on its own clock and is forgotten in two hours. A steady
-- trickle of artillery kills must not keep an old rocket alive.
-- Event handlers just add to map.retribution; the gain is dated here.
local retribution = {}
local STEP, SLOTS = 3600, 120 -- one minute, two hours

function retribution.fade(map, tick)
    local value = map.retribution or 0
    local memory = map.retributionMemory
    if not memory then
        if value <= 0 then return end
        memory = {value = 0, slots = {}}
        map.retributionMemory = memory
    end
    local now = math.floor(tick / STEP)
    local gain = value - memory.value
    if gain == 0 and memory.updated == now then return end
    if gain < 0 then
        -- The surface was prepared anew: its old record belongs to nobody.
        memory.slots, memory.first, gain = {}, nil, value
    elseif memory.updated and now - memory.updated >= SLOTS then
        memory.slots, memory.first = {}, nil -- slept through the whole period
    end
    local slots = memory.slots
    if gain > 0 then
        slots[now] = (slots[now] or 0) + gain
        memory.first = memory.first or now
    end
    local total = 0
    for slot = memory.first or now, now do
        local amount = slots[slot]
        if amount then
            local age = now - slot
            if age >= SLOTS then slots[slot] = nil
            else total = total + amount * (1 - age / SLOTS) end
        end
    end
    map.retribution = total
    if total <= 0 then
        map.retributionMemory = nil
        return
    end
    memory.first = math.max(memory.first, now - SLOTS + 1)
    memory.value, memory.updated = total, now
end

return retribution
