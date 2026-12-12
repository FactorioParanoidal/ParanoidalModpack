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
            offsets[#offsets + 1] = {cx * 32 + 16, cy * 32 + 16}
        end
    end
    chunk_offsets_cache[inside_size] = offsets
    return offsets
end

-- Move pollution outside and return the position scratch to this invocation's caller.
local function move_pollution(factory, chunk)
    local inside_surface = factory.inside_surface
    if not (inside_surface and inside_surface.valid) or not inside_surface.pollutant_type then return nil, chunk end

    local pollution = 0
    local inside_x, inside_y = factory.inside_x, factory.inside_y
    -- Packed rooms can still run. Keep every chunk and the original export order.
    local get_pollution, pollute = inside_surface.get_pollution, inside_surface.pollute
    chunk = chunk or {0, 0}
    for _, offset in ipairs(chunk_offsets(factory.layout and factory.layout.inside_size or 30)) do
        chunk[1], chunk[2] = inside_x + offset[1], inside_y + offset[2]
        local cp = get_pollution(chunk)
        if cp ~= 0 then
            pollute(chunk, -cp)
            pollution = pollution + cp
        end
    end

    local total = pollution + (factory.stored_pollution or 0)
    if total == 0 then return 0, chunk end

    local outside_surface = factory.outside_surface
    if factory.built and outside_surface and outside_surface.valid then
        local pollutant_type = outside_surface.pollutant_type
        if not pollutant_type then
            factory.stored_pollution = 0 -- there is no pollution on the receiving surface
            return 0, chunk
        end

        local multiplier = pollution_multipliers[pollutant_type.name] or 1
        local pollution_to_release = total * multiplier
        chunk[1], chunk[2] = factory.outside_x, factory.outside_y
        outside_surface.pollute(chunk, pollution_to_release)
        factory.stored_pollution = 0
        return pollution_to_release, chunk
    end
    factory.stored_pollution = total
    return 0, chunk
end

-- The single-factory export still returns only the amount released (nil when unknown).
local function update_pollution(factory)
    local released = move_pollution(factory)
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
    local chunk, launches
    for _, factory in pairs(factorissimo.factory_group(group)) do
        local released
        released, chunk = move_pollution(factory, chunk)
        launches = sample_factory(factory, released, tick, launches) or launches
    end
end)

return update_pollution
