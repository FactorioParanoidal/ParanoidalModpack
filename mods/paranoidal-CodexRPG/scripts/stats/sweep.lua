-- Only visit chunks known to the engine. A remote outpost must not turn the
-- gap between it and the factory into millions of empty chart/pole queries.
-- LuaChunkIterator and the pending strip/network all belong to the saved job.
local S = {}
local WIDTH = 16

local function mark(work, chunk)
    local x, y = chunk.x, chunk.y
    local group = math.floor(x / WIDTH)
    -- Chunk coordinates are within +/-31250 on a Factorio surface.
    local key = y * 65536 + group
    local strip = work.index[key]
    if not strip then
        local left = group * WIDTH
        strip = {left = left, y = y, bits = 0, lo = x, hi = x}
        work.index[key] = strip
        work.strips[#work.strips + 1] = strip
    end
    local mask = bit32.lshift(1, x - strip.left)
    if bit32.band(strip.bits, mask) ~= 0 then return false end
    strip.bits = bit32.bor(strip.bits, mask)
    strip.lo, strip.hi = math.min(strip.lo, x), math.max(strip.hi, x)
    return true
end

local function scan(work, surface, force, a, budget)
    local it = work.iterator
    if not it.valid then return nil end
    local ops = 0
    while ops + 3 <= budget do
        local chunk = it()
        if not chunk then
            work.iterator, work.index = nil, nil
            return ops
        end
        ops = ops + 2
        if surface.is_chunk_generated(chunk) and mark(work, chunk) then
            a.generated = a.generated + 1
            ops = ops + 1
            if force.is_chunk_charted(surface, chunk) then
                a.charted = a.charted + 1
                local d2 = (chunk.x - work.sx)^2 + (chunk.y - work.sy)^2
                a.far2 = math.max(a.far2, d2)
            end
        end
    end
    return ops
end

local function count_cell(a, strip, pole)
    local p = pole.position
    local dx = math.floor(p.x / 32) - strip.left
    -- Area searches intersect collision boxes. Only the strip owning the
    -- centre may count the pole, even for one spanning a strip boundary.
    if dx < 0 or dx >= WIDTH or math.floor(p.y / 32) ~= strip.y then return false end
    local mask = bit32.lshift(1, dx)
    if bit32.band(strip.bits, mask) == 0 then return false end
    if bit32.band(strip.occupied or 0, mask) == 0 then
        strip.occupied = bit32.bor(strip.occupied or 0, mask)
        a.footprint = a.footprint + 1
    end
    return true
end

function S.step(job, force, surface, budget, begin_network, sample_network)
    if not surface then return true end
    local a, work = job.acc, job.map_work
    if not work then
        local spawn = force.get_spawn_position(surface)
        work = {iterator = surface.get_chunks(), strips = {}, index = {}, seen = {},
            sx = math.floor(spawn.x / 32), sy = math.floor(spawn.y / 32)}
        job.map_work = work
    end
    local ops = 0
    if work.iterator then
        ops = scan(work, surface, force, a, budget)
        if not ops then job.reset = true; return false end
        if work.iterator then return false end
    end
    local surface_index -- Only within this step, never carried across ticks.
    while ops + 6 <= budget do
        if work.network then
            local cost, sampled = sample_network(a, work.network, budget - ops)
            ops = ops + cost
            if sampled == nil then return false end
            if sampled then work.seen[work.network.id] = true end
            work.network = nil
        elseif not work.poles then
            local strip = work.strips[#work.strips]
            if not strip then job.map_work = nil; return true end
            work.poles = surface.find_entities_filtered{
                area = {{strip.lo * 32, strip.y * 32}, {(strip.hi + 1) * 32, (strip.y + 1) * 32}},
                type = "electric-pole", force = force,
            }
            work.i = 1
            ops = ops + 1
        else
            local pole = work.poles[work.i]
            if not pole then
                work.poles = nil
                work.strips[#work.strips] = nil
            else
                work.i = work.i + 1
                ops = ops + 3
                if pole.valid and pole.force == force then
                    surface_index = surface_index or surface.index
                    if pole.surface_index == surface_index and count_cell(a, work.strips[#work.strips], pole) then
                        local id = pole.electric_network_id
                        if id and not work.seen[id] then
                            work.network = begin_network(pole, id)
                            ops = ops + 3
                        end
                    end
                end
            end
        end
    end
    return false
end

return S
