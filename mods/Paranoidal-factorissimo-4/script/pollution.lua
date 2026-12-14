local pollution_multipliers = {
    spores = 1.5,
    pollution = 1,
}

-- Factory centres lie on chunk corners. The chunks covered by the interior (walls included) are collected:
-- 4 for buildings 1-3, 16 for building 4 (Paranoidal, 90x90 inside). Cached by interior size.
local chunk_offsets_cache = {}
local function chunk_offsets(inside_size)
    local offsets = chunk_offsets_cache[inside_size]
    if offsets then return offsets end
    local half = inside_size / 2 + 1
    local first, last = math.floor(-half / 32), math.floor((half - 1) / 32)
    offsets = {}
    for cx = first, last do
        for cy = first, last do
            offsets[#offsets + 1] = cx * 32 + 16
            offsets[#offsets + 1] = cy * 32 + 16
        end
    end
    chunk_offsets_cache[inside_size] = offsets
    return offsets
end

-- Bind the two methods once per run of rooms on the same floor. The pollutant
-- can be overridden and nested rooms can add pollution mid-batch: read both live.
local function move_pollution(factory, batch)
    local inside_surface = factory.inside_surface
    if not (inside_surface and inside_surface.valid and inside_surface.pollutant_type) then return end
    if batch.surface ~= inside_surface then
        batch.surface = inside_surface
        batch.read, batch.pollute = inside_surface.get_pollution, inside_surface.pollute
    end
    local get_pollution, pollute, chunk = batch.read, batch.pollute, batch.chunk
    local pollution = 0
    local inside_x, inside_y = factory.inside_x, factory.inside_y
    -- Packed rooms can still run. Keep every chunk and the original export order.
    local offsets = chunk_offsets(factory.layout and factory.layout.inside_size or 30)
    for i = 1, #offsets, 2 do
        chunk[1], chunk[2] = inside_x + offsets[i], inside_y + offsets[i + 1]
        local cp = get_pollution(chunk)
        if cp ~= 0 then
            pollute(chunk, -cp)
            pollution = pollution + cp
        end
    end

    local total = pollution + (factory.stored_pollution or 0)
    if total == 0 then return 0 end

    local outside_surface = factory.outside_surface
    if factory.built and outside_surface and outside_surface.valid then
        local pollutant_type = outside_surface.pollutant_type
        if not pollutant_type then
            factory.stored_pollution = 0 -- there is no pollution on the receiving surface
            return 0
        end

        local multiplier = pollution_multipliers[pollutant_type.name] or 1
        local pollution_to_release = total * multiplier
        chunk[1], chunk[2] = factory.outside_x, factory.outside_y
        outside_surface.pollute(chunk, pollution_to_release)
        factory.stored_pollution = 0
        return pollution_to_release
    end
    factory.stored_pollution = total
    return 0
end

-- The single-factory export still returns only the amount released (nil when unknown).
local function update_pollution(factory)
    local released = move_pollution(factory, {chunk = {0, 0}})
    return released
end

-- Every factory is handled once per 60 ticks: a quarter of them every 15 ticks, split by id.
-- IDs have holes and are not reused; the derived quarter index keeps the same sampling phase.
-- The same pass samples the state of the factory (script/stats.lua).
factorissimo.on_nth_tick(15, function(event)
    local tick = event.tick
    local group = (tick / 15) % 4
    local sample_factory = factorissimo.sample_factory
    -- Native calls consume the position by value. The scratch stays inside this batch.
    local batch, launches
    for _, factory in pairs(factorissimo.factory_group(group)) do
        batch = batch or {chunk = {0, 0}}
        local released = move_pollution(factory, batch)
        launches = sample_factory(factory, released, tick, launches, batch) or launches
    end
end)

return update_pollution
