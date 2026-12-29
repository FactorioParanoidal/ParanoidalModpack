-- A ready ballistic silo owns one hidden firing proxy. An ordinary rocket
-- carrying a legacy M.I.R.V. instead leaves an independent five-shot launcher.
-- Keep the two paths separate: an orphaned proxy must never become orbital.
local shared = require('shared')
local strike = require('strike')
local events = defines.events
local READY = defines.rocket_silo_status.rocket_ready
local LAUNCHER, AMMO = 'mirv-launcher', 'mirv-ammo'
local VANISH_HEIGHT = 100
local function valid(object) return object and object.valid end

-- launch_rocket raises on_rocket_launch_ordered synchronously. A target exists
-- only for the duration of this call until the actual rocket claims it.
local firing = {}
local status = defines.rocket_silo_status
local ascending = {
    [status.launch_starting] = true, [status.launch_started] = true,
    [status.engine_starting] = true, [status.arms_retract] = true, [status.rocket_flying] = true,
}

-- The three original maps remain authoritative for old saves. New maps hold
-- only the short-lived work to be performed outside the engine's shot/clone.
local function state()
    local s = storage.mirv
    if not s then s = {}; storage.mirv = s end
    if not s.silos then s.silos = {} end
    if not s.launchers then s.launchers = {} end
    if not s.flying then s.flying = {} end
    return s
end

local update, tick
local polling, flying = false, false
local function subscriptions()
    local s = storage.mirv
    local inspect = s and s.silos and next(s.silos) ~= nil or false
    local work = s and ((s.flying and next(s.flying)) or (s.post_shot and next(s.post_shot))
        or (s.copied_proxies and next(s.copied_proxies))) ~= nil or false
    if polling ~= inspect then
        polling = inspect
        script.on_nth_tick(30, inspect and update or nil)
    end
    if flying ~= work then
        flying = work
        script.on_event(events.on_tick, work and tick or nil)
    end
end

local function register(entity)
    if not (valid(entity) and entity.name == shared.silo) then return end
    local s, unit = state(), entity.unit_number
    local row = s.silos[unit]
    if not row then
        row = {entity = entity}
        s.silos[unit] = row
    end
    if not row.registration then row.registration = script.register_on_object_destroyed(entity) end
    if valid(row.launcher) then
        row.launcher_id = row.launcher.unit_number
        s.launchers[row.launcher_id] = unit
        if not row.proxy_registration then row.proxy_registration = script.register_on_object_destroyed(row.launcher) end
    end
    subscriptions()
    return row
end

local function detach(s, row)
    local entity, id = row.launcher, row.launcher_id
    if valid(entity) then id = entity.unit_number end
    if id then s.launchers[id] = nil end
    row.launcher, row.launcher_id, row.proxy_registration, row.loaded = nil, nil, nil, nil
    if valid(entity) then
        entity.disabled_by_script = true
        entity.destroy()
    end
end

local function forget(s, unit, row)
    detach(s, row)
    s.silos[unit], s.flying[unit] = nil, nil
end

local function create_launcher(silo, count)
    local entity = silo.surface.create_entity{name = LAUNCHER, position = silo.position, force = silo.force}
    if not valid(entity) then return end
    entity.destructible = false
    if entity.insert{name = AMMO, count = count} ~= count then entity.destroy(); return end
    return entity
end

local function reconcile(s, unit, row)
    local silo = row.entity
    if not valid(silo) then forget(s, unit, row); return end
    local proxy = row.launcher
    if s.flying[unit] or silo.rocket_silo_status ~= READY then
        if proxy or row.loaded then detach(s, row) end
        return
    end
    if valid(proxy) and proxy.surface == silo.surface and proxy.force == silo.force then
        local a, b = proxy.position, silo.position
        if a.x == b.x and a.y == b.y and proxy.get_item_count(AMMO) > 0 then
            if not row.proxy_registration then register(silo) end
            return
        end
    end
    if proxy or row.loaded then detach(s, row) end
    proxy = create_launcher(silo, 1)
    if not proxy then return end
    row.loaded, row.launcher, row.launcher_id = true, proxy, proxy.unit_number
    row.proxy_registration = script.register_on_object_destroyed(proxy)
    s.launchers[row.launcher_id] = unit
end

update = function()
    local s = state()
    for unit, row in pairs(s.silos) do reconcile(s, unit, row) end
    subscriptions()
end

local function arrive(row)
    local target = row.target
    row.target, row.flying_rocket, row.launch_y = nil, nil, nil
    if not target or not valid(row.entity) then return end
    local surface = game.get_surface(target.surface_index)
    if not surface then return end
    local silo = row.entity
    -- Older targets predate the launch snapshot.
    local force = target.force or silo.force
    if not valid(force) then return end
    local origin = target.origin or (silo.surface == surface and silo.position or target.position)
    strike.launch(surface, target.position, {position = origin, force = force})
end

local function update_flight(s, unit)
    local row = s.silos[unit]
    local silo = row and row.entity
    if not valid(silo) then s.flying[unit] = nil; return end
    -- Older records contain the bool only. Do not follow a replacement rocket
    -- when our exact flight has already disappeared.
    local rocket = row.flying_rocket
    if not rocket and ascending[silo.rocket_silo_status] then rocket = silo.rocket end
    if not valid(rocket) then
        s.flying[unit], row.target, row.flying_rocket, row.launch_y = nil, nil, nil, nil
        return
    end
    if not row.flying_rocket then row.flying_rocket = rocket end
    if not row.launch_y then row.launch_y = silo.position.y end
    if rocket.position.y >= row.launch_y - VANISH_HEIGHT then return end
    s.flying[unit] = nil
    local pod = rocket.attached_cargo_pod
    if valid(pod) then pod.destroy() end
    if valid(rocket) then rocket.destroy() end
    arrive(row)
end

tick = function()
    local s = state()
    local copies, shots = s.copied_proxies, s.post_shot
    -- Detach both queues before destroying anything: callbacks may add work
    -- for the next tick. Flight alone needs neither queue.
    if copies then s.copied_proxies = nil end
    if shots then s.post_shot = nil end
    if copies then
        for _, proxy in pairs(copies) do if valid(proxy) then proxy.destroy() end end
    end
    -- Check ammo *after* the engine has accounted for the shot. During a
    -- script effect the last round may or may not still be in the stack.
    if shots then
        for id, launcher in pairs(shots) do
            if valid(launcher) and not s.launchers[id] and launcher.get_item_count(AMMO) == 0 then launcher.destroy() end
        end
    end
    for unit in pairs(s.flying) do update_flight(s, unit) end
    subscriptions()
end

local function order(event)
    local silo = event.rocket_silo
    if not (valid(silo) and silo.name == shared.silo) then return end
    local s, unit = state(), silo.unit_number
    local row = s.silos[unit] or register(silo)
    if s.flying[unit] and row.flying_rocket == event.rocket then return end
    local shot = firing[unit]
    -- A manual order must not inherit the previous flight's target, even if
    -- that rocket vanished between ticks. Consume a pending shot only once.
    row.target = nil
    if shot and shot.silo == silo and (not shot.rocket or shot.rocket == event.rocket) then
        row.target = shot.target
        firing[unit] = nil
    end
    detach(s, row)
    row.flying_rocket = event.rocket
    row.launch_y = row.target and row.target.origin.y or silo.position.y
    s.flying[unit] = true
    subscriptions()
end

local function launched(event)
    local silo, rocket = event.rocket_silo, event.rocket
    if not valid(silo) then return end
    if silo.name == shared.silo then
        local s, unit = state(), silo.unit_number
        local row = s.silos[unit]
        if row and s.flying[unit] and (not row.flying_rocket or row.flying_rocket == rocket) then
            s.flying[unit] = nil
            arrive(row)
            subscriptions()
        end
        return
    end
    if not valid(rocket) or rocket.name == shared.silo_rocket then return end
    local pod = rocket.attached_cargo_pod
    local holder = valid(pod) and pod or rocket
    if holder.get_item_count({name = shared.missile}) > 0 then create_launcher(silo, 5) end
end

local function trigger(event)
    if event.effect_id == 'mirv-pollute' then strike.pollute(event); return end
    if event.effect_id ~= 'mirv-launch' then return end
    local source, point = event.source_entity, event.target_position
    if not (valid(source) and source.name == LAUNCHER and point) then return end
    local s, id, surface = state(), source.unit_number, source.surface
    if s.copied_proxies and s.copied_proxies[id] then return end
    local unit = s.launchers[id]
    local row = unit and s.silos[unit]
    if unit and not (row and valid(row.entity) and row.launcher == source) then
        s.launchers[id] = nil
        source.destroy()
        return
    end
    if row then
        local silo = row.entity
        local a, b = source.position, silo.position
        if s.flying[unit] or firing[unit] or silo.rocket_silo_status ~= READY
                or source.force ~= silo.force or surface ~= silo.surface or a.x ~= b.x or a.y ~= b.y then
            detach(s, row)
            return
        end
    end
    for _, flare in pairs(surface.find_entities_filtered{name = 'mirv-flare', position = point, force = source.force}) do
        flare.destroy()
    end
    if not unit then
        strike.launch(surface, point, source)
        s.post_shot = s.post_shot or {}
        s.post_shot[id] = source
        subscriptions()
        return
    end
    local silo = row.entity
    local shot = {silo = silo, rocket = silo.rocket, target = {
        surface_index = surface.index, position = {x = point.x, y = point.y},
        force = silo.force, origin = silo.position,
    }}
    detach(s, row)
    firing[unit] = shot
    local started = silo.launch_rocket()
    if firing[unit] == shot then firing[unit] = nil end
    if not started and valid(silo) and s.silos[unit] == row then reconcile(s, unit, row) end
    subscriptions()
end

local function destroyed(event)
    if event.type ~= defines.target_type.entity or not event.useful_id or event.useful_id == 0 then return end
    local s, id = storage.mirv, event.useful_id
    if not (s and s.silos and s.launchers) then return end
    local row = s.silos[id]
    if row and not valid(row.entity) and (not row.registration or row.registration == event.registration_number) then
        forget(s, id, row)
        subscriptions()
        return
    end
    local unit = s.launchers[id]
    if not unit then return end
    local owner = s.silos[unit]
    if owner and owner.launcher_id == id then
        if owner.proxy_registration and owner.proxy_registration ~= event.registration_number then return end
        owner.launcher, owner.launcher_id, owner.proxy_registration, owner.loaded = nil, nil, nil, nil
    end
    s.launchers[id] = nil
end

local function cloned(event)
    local entity = event.destination
    if not valid(entity) then return end
    if entity.name == shared.silo then register(entity); return end
    if entity.name ~= LAUNCHER then return end
    -- A cloned hidden turret is not another paid missile. Let clone_area
    -- finish before removing it. A ready cloned silo gets its own proxy.
    entity.disabled_by_script = true
    local s = state()
    s.copied_proxies = s.copied_proxies or {}
    s.copied_proxies[entity.unit_number] = entity
    subscriptions()
end

local function setup()
    local s = state()
    for _, surface in pairs(game.surfaces) do
        for _, silo in pairs(surface.find_entities_filtered{name = shared.silo}) do register(silo) end
    end
    for id, unit in pairs(s.launchers) do
        local row = s.silos[unit]
        if not row or not valid(row.launcher) or row.launcher.unit_number ~= id then s.launchers[id] = nil end
    end
    for _, force in pairs(game.forces) do
        local tech, recipe = force.technologies['mirv-technology'], force.recipes[shared.silo]
        if tech and tech.researched and recipe then recipe.enabled = true end
    end
    subscriptions()
end

local function built(event) register(event.entity) end
local filters = {{filter = 'name', name = shared.silo}}
for _, event in ipairs({events.on_built_entity, events.on_robot_built_entity, events.script_raised_built,
    events.script_raised_revive, events.on_space_platform_built_entity}) do script.on_event(event, built, filters) end
script.on_event(events.on_entity_cloned, cloned, {{filter = 'name', name = shared.silo}, {filter = 'name', name = LAUNCHER}})
script.on_event(events.on_object_destroyed, destroyed)
script.on_event(events.on_forces_merging, function(event)
    local s = storage.mirv
    if not (s and s.silos) then return end
    for unit in pairs(s.flying or {}) do
        local row = s.silos[unit]
        if row and row.target and row.target.force == event.source then row.target.force = event.destination end
    end
end)
script.on_event(events.on_rocket_launch_ordered, order)
script.on_event(events.on_rocket_launched, launched)
script.on_event(events.on_cargo_pod_finished_ascending, function(event)
    local pod = event.cargo_pod
    if valid(pod) and pod.name == shared.cargo_pod then pod.destroy() end
end)
script.on_event(events.on_script_trigger_effect, trigger)
script.on_init(setup)
script.on_configuration_changed(setup)
script.on_load(subscriptions)
remote.add_interface('mirv', {call_nuke = strike.launch})
