-- Only a sign reading charge creates a surface/force list. The one-minute
-- sweep also discovers accumulators created or moved without a raised event.
local M = {period = 60 * 60}
local function expired(cache) return game.tick - cache.tick >= M.period end

function M.prune()
    local caches = storage.hs_accumulators
    if not caches then return end
    for surface, by_force in pairs(caches) do
        for force, cache in pairs(by_force) do
            if expired(cache) then by_force[force] = nil end
        end
        if not next(by_force) then caches[surface] = nil end
    end
    if not next(caches) then storage.hs_accumulators = nil end
end

local function track(units, entity)
    local id = entity.unit_number
    if id then units[id] = {entity=entity, buffer=entity.electric_buffer_size} end
end

function M.add(entity)
    local lists = storage.hs_accumulators and storage.hs_accumulators[entity.surface_index]
    if not lists then return end
    local force = entity.force_index
    local cache = lists[force]
    if not cache then return end
    if expired(cache) then lists[force] = nil else track(cache.units, entity) end
end

local function units_on(surface, force, surface_index, force_index)
    local caches = storage.hs_accumulators
    if not caches then caches = {}; storage.hs_accumulators = caches end
    local by_force = caches[surface_index]
    if not by_force then by_force = {}; caches[surface_index] = by_force end
    local cache = by_force[force_index]
    if not cache or expired(cache) then
        cache = {tick=game.tick, units={}}
        for _, entity in pairs(surface.find_entities_filtered{type='accumulator', force=force}) do track(cache.units, entity) end
        by_force[force_index] = cache
    end
    return cache.units
end

function M.read(surface, force, memo)
    local surface_index, force_index = surface.index, force.index
    local key = 'charge:' .. surface_index .. ':' .. force_index
    local known = memo and memo[key]
    if known then return known[1], known[2] end
    local charge, capacity = 0, 0
    local units = units_on(surface, force, surface_index, force_index)
    for id, record in pairs(units) do
        local entity = record.entity
        if entity.valid and entity.surface_index == surface_index and entity.force_index == force_index then
            charge, capacity = charge + entity.energy, capacity + record.buffer
        else units[id] = nil end
    end
    if memo then memo[key] = {charge, capacity} end
    return charge, capacity
end

script.on_event({defines.events.on_surface_deleted, defines.events.on_surface_cleared}, function(event)
    if storage.hs_accumulators then storage.hs_accumulators[event.surface_index] = nil end
end)
return M
