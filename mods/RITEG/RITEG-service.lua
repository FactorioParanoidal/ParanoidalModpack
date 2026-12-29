local model = require('RITEG-model')
local Service = {}
local ln2 = math.log(2)
local tag = 'RITEG-replacement-unit'
local ticks_per_second = 60
local function valid(object) return object and object.valid end
local function same_position(a, b) return a.x == b.x and a.y == b.y end

function Service.drop(row, keep)
    local light, heater = row.render_obj, row.heater
    if valid(light) and (not keep or light ~= keep.render_obj) then light.destroy() end
    if valid(heater) and heater.name == model.heater and (not keep or heater ~= keep.heater) then heater.destroy() end
    row.render_obj, row.heater = nil, nil
end

local function accessories(row)
    local e = row.entity
    local light = row.render_obj
    local lit = valid(light)
    if lit and light.surface ~= e.surface then
        light.destroy()
        lit = valid(light)
    end
    if not lit then
        row.render_obj = rendering.draw_light{sprite = 'utility/light_small', surface = e.surface, target = e}
    end
    local heater = row.heater
    if valid(heater) then
        if heater.name == model.heater then
            if heater.surface == e.surface and heater.force == e.force and same_position(heater.position, e.position) then
                heater.temperature = 100
                return
            end
            heater.destroy()
        end
        row.heater = nil
    end
    if not prototypes.entity[model.heater] then return end
    heater = e.surface.create_entity{
        name = model.heater, position = e.position, force = e.force,
        preserve_ghosts_and_corpses = true, create_build_effect_smoke = false
    }
    row.heater = heater
    if valid(heater) then
        heater.destructible = false
        heater.temperature = 100
    end
end

-- The stored anchor is in W, capacity in J and half-life in seconds. Script-facing
-- electric-energy-interface production is J/tick. A delayed visit must not pause decay.
local function power(row, tick)
    local age = math.max(0, tick - row.first_tick)
    return row.first_power * 2 ^ (-age / (row.half_life * ticks_per_second)) / ticks_per_second
end

function Service.new(entity, tick, source, legacy_retired, recover_curve)
    local spec = model.units[entity.name]
    local reserve = spec.energy * (1 + entity.quality.level * 0.3)
    local start = math.max(0, entity.health * 1000)
    local row = {entity = entity, unit = entity.unit_number, name = entity.name, first_tick = tick,
        first_energy = reserve, first_power = start, half_life = reserve * ln2 / math.max(1, start)}
    if source and source.first_tick and source.first_power and source.half_life and source.half_life > 0 then
        -- A clone inherits the decay curve, never the light, heater or replacement order.
        row.first_tick, row.first_power = source.first_tick, source.first_power
        row.first_energy, row.half_life = source.first_energy or reserve, source.half_life
    elseif legacy_retired or recover_curve then
        -- An incomplete active record can have the same missing anchor as a
        -- legacy retirement. Recover its current output, not a new lifetime.
        local reference = math.max(1, entity.max_health * 1000)
        row.first_power = math.max(0, math.min(reference, entity.power_production * ticks_per_second))
        row.first_energy = reserve * row.first_power / reference
        row.half_life = reserve * ln2 / reference
        if legacy_retired then
            if entity.to_be_deconstructed() then row.pending = {legacy = true} else row.manual_hold = true end
        end
    end
    return row
end

local function refresh(row, tick)
    local e = row.entity
    row.power = power(row, tick)
    e.power_production = row.power
    -- Attachment, cancellation and moves use the same age as a regular visit.
    -- Never repair combat damage or write zero to a spent interface.
    local ceiling = math.max(1, math.floor(row.power * ticks_per_second / 1000))
    if e.health > ceiling then e.health = ceiling end
    if row.pending then Service.drop(row) else accessories(row) end
    row.next_service = tick + ticks_per_second
end

function Service.attach(row, tick, threshold)
    local e = row.entity
    row.unit, row.name = e.unit_number, e.name
    row.registration = script.register_on_object_destroyed(e)
    row.health_threshold = e.max_health * threshold / 100
    refresh(row, tick)
end

-- Only remove the exact ghost we created, still at its original site and without
-- additional tags or requests. A copied marker alone is never proof of ownership.
local function same_site(row, pending, force)
    local ghost = pending.ghost
    return valid(ghost) and ghost.unit_number == pending.id and ghost.name == 'entity-ghost'
        and ghost.ghost_name == row.name and ghost.quality.name == pending.quality
        and ghost.surface.index == pending.surface and ghost.force == force
        and (not pending.world or ghost.surface == pending.world) and same_position(ghost.position, pending.position)
end

local function pending_owner(pending)
    if not pending or pending.legacy then return end
    if pending.owner then return pending.owner end
    if pending.force then return game.forces[pending.force] end
end

local function owns_ghost(row, pending)
    if not pending or pending.legacy then return false end
    local ghost = pending.ghost
    local force = pending_owner(pending)
    if not valid(force) or not same_site(row, pending, force) then return false end
    local tags = ghost.tags
    if not tags or tags[tag] ~= row.unit or next(ghost.item_requests or {}) or ghost.item_request_proxy then return false end
    for key in pairs(tags) do if key ~= tag then return false end end
    return true
end

local function resume(row, tick, cancel_mark, hold)
    local e, pending = row.entity, row.pending
    row.pending, row.manual_hold = nil, hold
    -- Cancellation raises an event synchronously. Clear ownership first so that the
    -- callback cannot re-enter this path and cancel a different player's order.
    local owner = pending_owner(pending)
    if cancel_mark and e.valid and valid(owner) and e.force == owner and e.to_be_deconstructed(owner) then
        e.cancel_deconstruction(owner)
    end
    if pending and owns_ghost(row, pending) then pending.ghost.destroy{raise_destroy = true} end
    if e.valid and not row.pending then refresh(row, tick) end
end

function Service.cancelled(row, tick)
    if row.pending then resume(row, tick, false, true)
    elseif row.ordering then row.manual_hold = true end
end

function Service.moved(row, tick)
    local pending = row.pending
    if pending and not pending.legacy then
        local e = row.entity
        -- Some movers announce an unchanged placement. Do not tear down a
        -- healthy order or leave the generator held for a no-op teleport.
        if not owns_ghost(row, pending) or e.surface.index ~= pending.surface or e.force.index ~= pending.force
            or not same_position(e.position, pending.position) or not e.to_be_deconstructed(e.force) then
            resume(row, tick, true, true)
            return
        end
    end
    refresh(row, tick)
end

function Service.merged(row, source, destination, tick)
    local e, pending = row.entity, row.pending
    if not valid(e) or e.force ~= destination then return end
    if pending and not pending.legacy and pending.force == source then
        -- Only a real force merge transfers the script's mark to a new force.
        -- A moved ghost, a different order or a recycled index is not enough.
        pending.force, pending.owner = destination.index, destination
        if not owns_ghost(row, pending) or not same_position(e.position, pending.position)
            or e.surface.index ~= pending.surface or not e.to_be_deconstructed(destination) then
            resume(row, tick, true, true)
            return
        end
    end
    if valid(row.heater) and row.heater.force ~= destination then row.next_service = tick end
end

function Service.threshold(row, value, tick)
    local e = row.entity
    if not e.valid then return end
    row.health_threshold = e.max_health * value / 100
    row.manual_hold, row.retry_at, row.next_service = nil, nil, tick
    if row.pending and not row.pending.legacy and e.health >= row.health_threshold then
        resume(row, tick, true, false)
    end
end

local function request_replacement(row, tick)
    local e = row.entity
    -- Never turn a player's independent deconstruction or upgrade into a rebuild.
    if e.to_be_deconstructed() or e.to_be_upgraded() or e.item_request_proxy or not e.minable then return end
    local surface, position, force, quality = e.surface, e.position, e.force, e.quality
    row.retry_at = tick + 600
    if surface.count_entities_filtered{position = position, name = 'entity-ghost', limit = 1} > 0 then return end
    row.ordering = true
    local marked = e.order_deconstruction(force)
    row.ordering = nil
    if not marked or not e.valid or not valid(force) or e.force ~= force or row.manual_hold
        or not e.to_be_deconstructed(force) then return end
    if not valid(surface) or e.surface ~= surface or not same_position(e.position, position)
        or e.health >= row.health_threshold or e.to_be_upgraded() or e.item_request_proxy or not e.minable
        or surface.count_entities_filtered{position = position, name = 'entity-ghost', limit = 1} > 0 then
        e.cancel_deconstruction(force)
        return
    end
    local ghost = surface.create_entity{
        name = 'entity-ghost', inner_name = row.name, position = position, quality = quality,
        force = force, preserve_ghosts_and_corpses = true, tags = {[tag] = row.unit}
    }
    if not valid(ghost) then
        if e.valid and force.valid and e.force == force and e.to_be_deconstructed(force) then e.cancel_deconstruction(force) end
        return
    end
    local pending = {ghost = ghost, id = ghost.unit_number, surface = surface.index, position = position,
        force = force.index, quality = quality.name, owner = force, world = surface}
    row.pending = pending
    Service.drop(row)
    -- Publish only once ownership is recorded: a subscriber can cancel immediately.
    script.raise_script_built{entity = ghost}
    if row.pending == pending and e.valid and (e.item_request_proxy or not owns_ghost(row, pending) or e.force ~= pending.owner
        or not e.to_be_deconstructed(e.force) or e.surface ~= surface or not same_position(e.position, position)) then
        resume(row, tick, true, true)
    end
end

function Service.visit(row, tick)
    if tick < (row.next_service or 0) then return end
    local e = row.entity
    local pending = row.pending
    if pending then
        if not e.to_be_deconstructed() then resume(row, tick, false, true); return end
        if not pending.legacy and (e.item_request_proxy or not owns_ghost(row, pending) or e.surface.index ~= pending.surface
            or not same_position(e.position, pending.position) or e.force.index ~= pending.force
            or (pending.owner and e.force ~= pending.owner) or not e.to_be_deconstructed(e.force)) then
            resume(row, tick, true, true)
            return
        end
    end
    refresh(row, tick)
    if not pending and not row.manual_hold and tick >= (row.retry_at or 0) and e.health < row.health_threshold then
        request_replacement(row, tick)
    end
end

return Service
