-- One live order per surface/position. A paid impact must carry the launch's
-- marker, not just hit a cell that happens to be occupied again.
local events = require('scripts/events')
local payment = require('scripts/build-payment')
local refund = require('scripts/refunds').refund
local M = {}
local destroyed
local kinds = {build_tile='build', upgrade_tile='upgrade', repair='auto', destroy_tree='auto', destroy_rock='auto'}

local function key(pos, surface)
    return (surface and (surface .. ':') or '') .. pos.x .. ',' .. pos.y
end

function M.same_position(a, b)
    return a and b and a.x == b.x and a.y == b.y
end

local function surface_of(data)
    if data.surface_index then return data.surface_index end
    local target = data.entity or data.ghost or data.tile
    if target and target.valid then return target.surface.index end
end

local function lookup(pos, surface)
    local pending = storage.pending_actions
    if not pending then return end
    local k = key(pos, surface)
    if pending[k] then return pending[k], k end
    k = key(pos)
    local old = pending[k]
    if old and surface_of(old) == surface then return old, k end
end

local function sync()
    local flights = storage.nano_upgrade_flights
    script.on_event(defines.events.on_object_destroyed, flights and next(flights) and destroyed or nil)
end

local function close(data, k)
    local pending = storage.pending_actions
    if not pending or pending[k] ~= data then return false end
    pending[k] = nil
    if data.flight_id then
        local flights, sources = storage.nano_upgrade_flights, storage.nano_upgrade_sources
        if flights then flights[data.flight_id] = nil end
        if sources and data.marker_id then sources[data.marker_id] = nil end
        if not flights or not next(flights) then
            storage.nano_upgrade_flights, storage.nano_upgrade_sources = nil, nil
            sync()
        end
        if data.marker and data.marker.valid then data.marker.destroy() end
    end
    return true
end

local function cancel(data, k, excluding)
    if close(data, k) then
        local position = data.position
        if not position then
            local x, y = k:match('^([^,]+),([^,]+)$')
            if x and y then position = {x=tonumber(x), y=tonumber(y)} end
        end
        refund(data, surface_of(data), position, excluding)
    end
end

local function current(data)
    local owner, actor = data.player, data.actor
    return owner and owner.valid and actor and actor.valid and owner.character == actor and actor.player == owner
        and actor.surface_index == data.surface_index and (not data.force_index or data.force_index == owner.force_index)
        and (not data.force or data.force == owner.force)
end

-- A new ghost can occupy a cell before the first projectile arrives.
-- Only marked flights have a unique source: late unmarked effects must not
-- be allowed to claim a replacement order by position alone.
local function obsolete(data)
    if not data.marker then return false end
    if not data.marker.valid or data.cancelled then return true end
    local target = data.ghost or data.entity
    return target and (not target.valid or target.surface_index ~= data.surface_index
        or not M.same_position(target.position, data.position))
end

function M.pending(pos, surface)
    local data, k = lookup(pos, surface)
    if not data then return false end
    if data.flight_id then
        if current(data) and not obsolete(data) then return true end
    elseif data.type ~= 'upgrade' and data.type ~= 'upgrade_tile' then
        return true
    end
    cancel(data, k)
    -- Refunding may expose another pending booking, including a legacy key.
    return lookup(pos, surface) ~= nil
end

function M.shoot(surface, name, source, target, speed)
    local origin = source.position or source
    return surface.create_entity{name=name, position=origin, force=source.force or target.force or 'player',
        source=source, target=target, speed=speed or 0.4}
end

local function start(data, projectile)
    local actor = data.actor
    local surface = actor.surface
    local automatic = kinds[data.type] == 'auto'
    local source = actor
    if not automatic then
        source = surface.create_entity{name='nano-upgrade-source', position=actor.position, force=data.force}
        if not (source and source.valid) then return false end
        source.destructible = false
        data.marker, data.marker_id = source, source.unit_number
    end
    local shot = M.shoot(surface, projectile, source, data.position)
    if not (shot and shot.valid) then return false end
    local id = script.register_on_object_destroyed(shot)
    data.flight_id = id
    local flights = storage.nano_upgrade_flights or {}
    local first = not next(flights)
    flights[id], storage.nano_upgrade_flights = data, flights
    if data.marker_id then
        local markers = storage.nano_upgrade_sources or {}
        markers[data.marker_id], storage.nano_upgrade_sources = data, markers
    end
    if first then sync() end
    return true
end

function M.launch(target, player, data, projectile)
    local pos, surface = target.position, target.surface.index
    data.position, data.surface_index = pos, surface
    data.player, data.player_index, data.actor = player, player.index, player.character
    data.force, data.force_index = player.force, player.force_index
    if not current(data) or M.pending(pos, surface) then refund(data, surface, pos); return false end
    local k = key(pos, surface)
    storage.pending_actions = storage.pending_actions or {}
    storage.pending_actions[k] = data
    local ok, launched = pcall(start, data, projectile)
    if not ok or not launched then
        if not data.flight_id and data.marker and data.marker.valid then data.marker.destroy() end
        cancel(data, k)
        if not ok then events.report_error(launched) end
        return false
    end
    return true
end

-- A return effect is cosmetic; it must not settle or steal the following impact.
function M.actor(source, surface)
    if source.type == 'character' then return source.surface_index == surface and source or nil end
    if source.name ~= 'nano-upgrade-source' then return end
    local data = storage.nano_upgrade_sources and storage.nano_upgrade_sources[source.unit_number]
    if data and data.marker == source and data.surface_index == surface and current(data) then return data.actor end
end

function M.claim(source, pos, surface, kind)
    local data, k = lookup(pos, surface)
    if not data or (kinds[data.type] or data.type) ~= kind then return end
    if data.marker then
        if data.marker ~= source then return end
    elseif data.flight_id or source.type ~= 'character' or data.actor and data.actor ~= source or data.player ~= source.player then
        return -- unmarked legacy impact, or an automatic effect settled by shot destruction
    else
        data.actor, data.position, data.surface_index = source, pos, surface
    end
    if data.cancelled or not current(data) or not payment.matches(data) then cancel(data, k); return end
    if close(data, k) then return data end
end

-- Repair and leveler clouds are native effects. Their actor remains the
-- character. Only this projectile's destruction may free its reservation.
destroyed = function(event)
    local flights = storage.nano_upgrade_flights
    local data = flights and flights[event.registration_number]
    if data then
        local ok, err = pcall(cancel, data, key(data.position, data.surface_index))
        if not ok then events.report_error(err) end
    end
end

events.on({'on_init', 'on_load'}, sync)

local function retire(event)
    for k, data in pairs(storage.pending_actions or {}) do
        local owner = data.player
        local idx = data.player_index or (owner and owner.valid and owner.index)
        if (event.player_index and idx == event.player_index) or (event.surface_index and surface_of(data) == event.surface_index)
            or (event.source and data.force_index == event.source.index) then
            cancel(data, k, event.surface_index)
        end
    end
end

events.on({defines.events.on_player_died, defines.events.on_player_removed, defines.events.on_player_changed_force,
    defines.events.on_forces_merging, defines.events.on_pre_surface_deleted, defines.events.on_pre_surface_cleared}, retire)

function M.reset()
    for k, data in pairs(storage.pending_actions or {}) do cancel(data, k) end
end

events.on('on_configuration_changed', function()
    for k, data in pairs(storage.pending_actions or {}) do
        -- Old rows without an identifiable flight have no destruction fallback.
        if not data.flight_id or not current(data) or obsolete(data) then cancel(data, k) end
    end
    sync()
end)

local function changed(event)
    local entity = event.entity
    if not (entity and entity.valid) then return end
    local data = lookup(entity.position, entity.surface_index)
    if not data or data.entity ~= entity then return end
    local upgrade = event.name == defines.events.on_cancelled_upgrade or event.name == defines.events.on_marked_for_upgrade
    if upgrade and data.type == 'upgrade' or not upgrade and data.type == 'deconstruct' and not data.ground then
        data.cancelled = true
    end
end

events.on({defines.events.on_cancelled_upgrade, defines.events.on_marked_for_upgrade,
    defines.events.on_cancelled_deconstruction, defines.events.on_marked_for_deconstruction}, changed)
return M
