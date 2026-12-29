-- Flamethrower Wagon Reforged: two hidden flamethrower turrets ride on every wagon.
--
-- Load model:
--   * no wagons in the save: only name-filtered build/clone events and on_train_created are registered;
--   * a wagon whose train waits (station, signal, no path) costs nothing per tick, its train
--     state change wakes it up;
--   * a moving wagon: wagon.valid, speed, draw_data and two teleports per tick;
--   * a stopped wagon of a manual train: wagon.valid and speed per tick (it may start without events);
--   * fuel and sanity service: every wagon once per SERVICE_PERIOD ticks, spread evenly over the ticks.

local WAGON = "flamethrower-wagon"
local TURRET = "flamethrower-wagon-turret"
local MOD_DATA = "flamethrower-wagon-reforged"

local H_OFFSET = 2        -- turret distance from the wagon centre along the wagon
local V_OFFSET = -0.325   -- screen-space lift that puts the turrets on the wagon roof
local SERVICE_PERIOD = 60 -- ticks between two fuel/sanity services of one wagon
local PARK_CHECK = 2      -- ticks at zero speed before the train state is read
local fuel = require("script.fuel")
require("util") -- table.deepcopy in the clone handler

local ev = defines.events
local ts = defines.train_state
local ENTITY = defines.target_type.entity
local sin, cos, floor = math.sin, math.cos, math.floor
local TAU = 2 * math.pi

-- States a train can only leave through on_train_changed_state.
local PARKED = {
    [ts.wait_station] = true,
    [ts.wait_signal] = true,
    [ts.no_path] = true,
    [ts.no_schedule] = true,
    [ts.destination_full] = true,
}

local DIRECTIONS = {
    [0] = defines.direction.north,
    [1] = defines.direction.east,
    [2] = defines.direction.south,
    [3] = defines.direction.west,
}

--- Turret base direction quadrant: 0 north, 1 east, 2 south, 3 west.
---@param o number RealOrientation
local function quadrant(o)
    if o <= 0.125 or o > 0.875 then return 0 end
    if o <= 0.375 then return 1 end
    if o <= 0.625 then return 2 end
    return 3
end

-- Scratch positions: teleport/create_entity copy them, so they are reused without allocations.
local PA, PB = { 0, 0 }, { 0, 0 }

--- Writes the turret positions of a wagon into PA (front) and PB (back).
--- The speed term predicts the wagon position after this tick's train update.
---@return number orientation
local function place(wagon, speed)
    local dd = wagon.draw_data
    local o = dd.orientation
    local p = dd.position
    local r = o * TAU
    local s, c = sin(r), cos(r)
    local f1, f2 = speed + H_OFFSET, speed - H_OFFSET
    local x, y = p.x, p.y + V_OFFSET
    PA[1], PA[2] = x + f1 * s, y - f1 * c
    PB[1], PB[2] = x + f2 * s, y - f2 * c
    return o
end

-- Prototype data, identical on every peer; read lazily because on_load must not depend on it.
local fuels

local function load_prototypes()
    local md = prototypes.mod_data[MOD_DATA]
    fuels = md and md.data.fuels or {}
end

local function init_storage()
    storage.list = storage.list or {}     -- dense array of records, rec.li = index
    storage.units = storage.units or {}   -- unit_number of wagon and both turrets -> record
    storage.moving = storage.moving or {} -- dense array of records that are polled every tick, rec.mi = index
    storage.cursor = storage.cursor or 1  -- service position in storage.list
end

---------------------------------------------------------------------------------------------------
-- Dynamic handlers: registered only while at least one wagon exists (same rule in on_load).

local on_tick, on_destroyed, on_state, on_turret_died, on_rotated, on_mined, on_pre_mined
local live = false
-- A synchronous death or raised-destroy listener can split the train while
-- the old wagon is still valid. Never adopt it during its own retirement.
local retiring = {}
local TURRET_FILTER = { { filter = "name", name = TURRET } }
local PART_FILTER = { { filter = "name", name = WAGON }, { filter = "name", name = TURRET } }

local function sync_handlers()
    local want = storage.list[1] ~= nil
    if want == live then return end
    live = want
    script.on_event(ev.on_tick, want and on_tick or nil)
    script.on_event(ev.on_object_destroyed, want and on_destroyed or nil)
    script.on_event(ev.on_train_changed_state, want and on_state or nil)
    script.on_event({ev.on_player_rotated_entity, ev.on_player_flipped_entity, ev.script_raised_teleported}, want and on_rotated or nil)
    if want then
        script.on_event(ev.on_entity_died, on_turret_died, TURRET_FILTER)
        script.on_event(ev.on_pre_player_mined_item, on_pre_mined, TURRET_FILTER)
        script.on_event(ev.on_robot_pre_mined, on_pre_mined, TURRET_FILTER)
        script.on_event(ev.on_player_mined_entity, on_mined, PART_FILTER)
        script.on_event(ev.on_robot_mined_entity, on_mined, PART_FILTER)
        script.on_event(ev.on_space_platform_mined_entity, on_mined, PART_FILTER)
    else
        script.on_event(ev.on_entity_died, nil)
        script.on_event(ev.on_pre_player_mined_item, nil)
        script.on_event(ev.on_robot_pre_mined, nil)
        script.on_event(ev.on_player_mined_entity, nil)
        script.on_event(ev.on_robot_mined_entity, nil)
        script.on_event(ev.on_space_platform_mined_entity, nil)
    end
end

---------------------------------------------------------------------------------------------------
-- Records

local function activate(rec)
    if not rec.li or rec.pending then return end
    rec.idle = 0
    if rec.mi then return end
    local moving = storage.moving
    local n = #moving + 1
    moving[n] = rec
    rec.mi = n
end

local function deactivate(rec)
    local moving = storage.moving
    local i, n = rec.mi, #moving
    local last = moving[n]
    moving[i] = last
    last.mi = i
    moving[n] = nil
    rec.mi = nil
end

--- Removes a record from all tables; entities are not touched.
local function forget(rec)
    local units = storage.units
    units[rec.id] = nil
    if rec.t1 then units[rec.t1] = nil end
    if rec.t2 then units[rec.t2] = nil end
    if rec.mi then deactivate(rec) end
    local list = storage.list
    local i, n = rec.li, #list
    local last = list[n]
    list[i] = last
    last.li = i
    list[n] = nil
    rec.li = nil
    if n == 1 then
        storage.cursor, storage.service_credit = 1, nil
    elseif storage.cursor == n and i < n then
        storage.cursor = i -- the next due wagon moved to the removed slot
    elseif storage.cursor > n - 1 then
        storage.cursor = 1
    end
end

local function destroy(entity)
    if entity and entity.valid then entity.destroy() end
end

--- Removes the record and destroys what is left of the wagon and its turrets.
local function teardown(rec)
    if not rec.li then return end
    forget(rec)
    destroy(rec.a)
    destroy(rec.b)
    destroy(rec.wagon)
    sync_handlers()
end

local function make_turret(wagon, position, quarter)
    return wagon.surface.create_entity({
        name = TURRET,
        position = position,
        direction = DIRECTIONS[quarter],
        force = wagon.force,
        player = wagon.last_user,
        quality = wagon.quality,
        create_build_effect_smoke = false,
        raise_built = false,
    })
end

-- A pending clone or relocation owns plain data, never a reference to another
-- wagon's live helpers. A fresh helper has no fluid previously charged to it.
local function restore_clone(rec)
    local saved = rec.clone_snapshot
    if not saved then return end
    fuel.restore(rec, rec.a, saved[1])
    saved[1] = nil
    fuel.restore(rec, rec.b, saved[2])
    rec.clone_snapshot = nil
end

local function defer_helpers(rec)
    if not rec.li or rec.pending then return end
    local a, b = rec.a, rec.b
    rec.clone_snapshot = {fuel.snapshot(a), fuel.snapshot(b)}
    if rec.mi then deactivate(rec) end
    if rec.t1 then storage.units[rec.t1] = nil end
    if rec.t2 then storage.units[rec.t2] = nil end
    rec.a, rec.b, rec.t1, rec.t2, rec.w1, rec.w2 = nil, nil, nil, nil, nil, nil
    rec.rest_x, rec.rest_y, rec.rest_o = nil, nil, nil
    rec.pending, rec.retry_tick = true, game.tick + 1
    destroy(a)
    destroy(b)
end

local function create_turrets(rec)
    local wagon = rec.wagon
    local q = quadrant(place(wagon, 0))
    local a = make_turret(wagon, PA, q)
    local b = a and a.valid and make_turret(wagon, PB, (q + 2) % 4)
    if not (a and a.valid and b and b.valid) then
        destroy(a)
        destroy(b)
        rec.pending = true
        rec.retry_tick = game.tick + SERVICE_PERIOD
        if not rec.creation_warned then
            log("Flamethrower Wagon: helper creation failed for wagon " .. rec.id .. "; retry scheduled")
            rec.creation_warned = true
        end
        return false
    end
    rec.a, rec.b, rec.q = a, b, q
    rec.t1, rec.t2 = a.unit_number, b.unit_number
    rec.pending, rec.retry_tick, rec.creation_warned = nil, nil, nil
    storage.units[rec.t1], storage.units[rec.t2] = rec, rec
    rec.w1 = script.register_on_object_destroyed(a)
    rec.w2 = script.register_on_object_destroyed(b)
    local minable, destructible = wagon.minable_flag, wagon.destructible
    a.minable_flag, b.minable_flag = minable, minable
    a.destructible, b.destructible = destructible, destructible
    restore_clone(rec)
    activate(rec)
    return true
end

local function register(wagon)
    local id = wagon.unit_number
    if retiring[id] then return end
    local rec = storage.units[id]
    if rec then return rec end
    local list = storage.list
    local li = #list + 1
    rec = {wagon = wagon, id = id, li = li, idle = 0, pending = true}
    list[li], storage.units[id] = rec, rec
    rec.watcher = script.register_on_object_destroyed(wagon)
    create_turrets(rec)
    sync_handlers()
    return rec
end

---------------------------------------------------------------------------------------------------
-- Movement

-- A parked service may have just populated PA/PB to check for displacement.
local function move(rec, wagon, speed, orientation)
    local a, b = rec.a, rec.b
    if not (a and a.valid and b and b.valid) then
        defer_helpers(rec)
        return false
    end
    orientation = orientation or place(wagon, speed)
    local q = quadrant(orientation)
    local dq = (q - rec.q) % 4
    if dq ~= 0 then
        if dq == 2 then
            -- The wagon was flipped at once (rotation): turret b is at the front now.
            fuel.flip(rec)
            a, b = rec.a, rec.b
        else
            -- A curve crossed a quarter: the roof picture of the gun depends on the base direction.
            a.direction = DIRECTIONS[q]
            b.direction = DIRECTIONS[(q + 2) % 4]
        end
        rec.q = q
    end
    -- Turrets cannot teleport between surfaces. A partial failure must not
    -- leave a live gun firing at the previous location.
    local surface = wagon.surface_index
    if a.surface_index ~= surface or b.surface_index ~= surface or not a.teleport(PA) or not b.teleport(PB) then
        defer_helpers(rec)
        return false
    end
    if speed == 0 then
        rec.rest_x, rec.rest_y, rec.rest_o = PA[1], PA[2], orientation
    else
        rec.rest_o = nil
    end
    return true
end

---------------------------------------------------------------------------------------------------
-- Fuel

local function follow_owner(gun, force, minable, destructible)
    if gun.force ~= force then gun.force = force end
    if gun.minable_flag ~= minable then gun.minable_flag = minable end
    if gun.destructible ~= destructible then gun.destructible = destructible end
end

-- A silent teleport can displace a parked gun without moving its wagon.
-- Compare the native fixed-point position with a small rounding allowance.
local function displaced(gun, target)
    local pos = gun.position
    return math.abs(pos.x - target[1]) > 1 / 256 or math.abs(pos.y - target[2]) > 1 / 256
end

--- Services one record; returns false when the record was removed.
local function service(rec)
    local wagon, a, b = rec.wagon, rec.a, rec.b
    if not wagon.valid then teardown(rec); return false end
    if rec.pending then
        if game.tick < (rec.retry_tick or 0) or not create_turrets(rec) then return true end
        a, b = rec.a, rec.b
    end
    local surface = wagon.surface_index
    if not (a and a.valid and b and b.valid) or a.surface_index ~= surface or b.surface_index ~= surface then
        defer_helpers(rec)
        return true
    end
    local force, minable, destructible = wagon.force, wagon.minable_flag, wagon.destructible
    follow_owner(a, force, minable, destructible)
    follow_owner(b, force, minable, destructible)
    if wagon.speed ~= 0 then
        if not rec.mi then activate(rec) end
    else
        local orientation = place(wagon, 0)
        if (rec.rest_o ~= orientation or rec.rest_x ~= PA[1] or rec.rest_y ~= PA[2]
            or displaced(a, PA) or displaced(b, PB)) and not move(rec, wagon, 0, orientation) then return true end
    end
    if not fuels then load_prototypes() end
    fuel.service(rec, fuels)
    return true
end

---------------------------------------------------------------------------------------------------
-- Dynamic handlers

on_tick = function()
    local moving = storage.moving
    for i = #moving, 1, -1 do
        local rec = moving[i]
        if rec then -- a teardown during this loop may shrink the array
            local wagon = rec.wagon
            if not wagon.valid then
                teardown(rec)
            else
                local speed = wagon.speed
                if speed ~= 0 then
                    rec.idle = 0
                    move(rec, wagon, speed)
                else
                    local idle = rec.idle + 1
                    rec.idle = idle
                    if idle == 1 then
                        move(rec, wagon, 0) -- settle exactly where the wagon stopped
                    elseif idle == PARK_CHECK then
                        local train = wagon.train
                        if train and train.valid and PARKED[train.state] then deactivate(rec) end
                    end
                end
            end
        end
    end

    local list = storage.list
    local n = #list
    if n == 0 then return end
    -- Carry fractional work forward rather than rounding up every tick.
    local credit = (storage.service_credit or SERVICE_PERIOD - 1) + n
    if credit < SERVICE_PERIOD then
        storage.service_credit = credit
        return
    end
    local cursor = storage.cursor
    local count = floor(credit / SERVICE_PERIOD)
    storage.service_credit = credit % SERVICE_PERIOD
    for _ = 1, count do
        if cursor > n then cursor = 1 end
        if service(list[cursor]) then cursor = cursor + 1 end
        n = #list
        if n == 0 then return end -- forget() resets the cursor and credit
    end
    storage.cursor = cursor
end

on_destroyed = function(event)
    if event.type ~= ENTITY then return end
    local id = event.useful_id
    local rec = storage.units[id]
    if not rec then return end
    local registration = id == rec.id and rec.watcher or id == rec.t1 and rec.w1 or id == rec.t2 and rec.w2
    if registration and registration ~= event.registration_number then return end
    if not rec.wagon.valid then
        teardown(rec)
    elseif not rec.pending and not (rec.a.valid and rec.b.valid) then
        -- A silently removed helper is not a killed or mined wagon.
        defer_helpers(rec)
    end
end

on_state = function(event)
    local train = event.train
    if not train.valid then return end
    local wagons = train.fluid_wagons
    local units = storage.units
    for i = 1, #wagons do
        local rec = units[wagons[i].unit_number]
        if rec then activate(rec) end
    end
end

-- Service can be up to a second old. Mirror a newly protected wagon before
-- the engine creates the proxy's mining result, never by deleting a buffer item.
on_pre_mined = function(event)
    local turret = event.entity
    if not (turret and turret.valid) then return end
    local rec = storage.units[turret.unit_number]
    if rec and (turret == rec.a or turret == rec.b) and (not rec.wagon.valid or not rec.wagon.minable_flag) then
        turret.minable_flag = false
    end
end

-- Both proxy turrets and the wagon can be mined. The engine already supplied
-- one wagon item to this event; remove the siblings before another mining action.
on_mined = function(event)
    local entity = event.entity
    if not (entity and entity.valid) then return end
    local rec = storage.units[entity.unit_number]
    if not rec then return end
    retiring[rec.id] = true
    forget(rec)
    if rec.a ~= entity then destroy(rec.a) end
    if rec.b ~= entity then destroy(rec.b) end
    if rec.wagon ~= entity and rec.wagon.valid then rec.wagon.destroy({raise_destroy = true}) end
    retiring[rec.id] = nil
    sync_handlers()
end

--- A killed turret kills its wagon (remnants, death events, ghost for rebuilding).
on_turret_died = function(event)
    local turret = event.entity
    if not (turret and turret.valid) then return end
    local rec = storage.units[turret.unit_number]
    if not rec or retiring[rec.id] then return end
    local wagon = rec.wagon
    if wagon.valid then
        -- Protection may have changed since service. Never bypass it with
        -- destroy(); the helper's destruction watcher will rebuild the pair.
        if not wagon.destructible then return end
        local cause = event.cause
        if cause and not cause.valid then cause = nil end
        retiring[rec.id] = true
        local killed = wagon.die(event.force, cause)
        retiring[rec.id] = nil
        if not rec.li or (not killed and wagon.valid) then return end
    end
    forget(rec)
    destroy(rec.a == turret and rec.b or rec.a)
    sync_handlers()
end

on_rotated = function(event)
    local entity = event.entity
    if not (entity and entity.valid) or (entity.name ~= WAGON and entity.name ~= TURRET) then return end
    local rec = storage.units[entity.unit_number]
    if rec then activate(rec) end
end

---------------------------------------------------------------------------------------------------
-- Static handlers

local function on_built(event)
    local wagon = event.entity
    if wagon and wagon.valid and wagon.name == WAGON then register(wagon) end
end

--- Adopt scripted builds, and recheck parked wagons when their train is split or joined.
local function on_train_created(event)
    local train = event.train
    if not (train and train.valid) then return end
    local wagons = train.fluid_wagons
    local units = storage.units
    for i = 1, #wagons do
        local wagon = wagons[i]
        local rec = units[wagon.unit_number]
        if rec then
            activate(rec)
        elseif wagon.name == WAGON then
            register(wagon)
        end
    end
end

-- Plain data survives a deferred clone even if its source wagon is removed meanwhile.
local function clone_snapshot(rec)
    if rec.pending then return rec.clone_snapshot and table.deepcopy(rec.clone_snapshot) end
    -- One watcher can already be queued while the opposite helper is alive.
    -- snapshot() represents only the missing side as an empty record.
    return {fuel.snapshot(rec.a), fuel.snapshot(rec.b)}
end

local function on_cloned(event)
    local dst = event.destination
    if not (dst and dst.valid) then return end
    if dst.name == TURRET then
        -- A cloned wagon gets its own turrets; area clones must not leave copies behind.
        if not storage.units[dst.unit_number] then dst.destroy() end
        return
    end
    if dst.name ~= WAGON then return end
    local rec = register(dst)
    if not rec then return end
    local src = event.source
    local old = src and src.valid and storage.units[src.unit_number]
    if not old or old.wagon ~= src or old == rec or rec.clone_received then return end
    -- on_train_created may already have registered the new wagon. Registration
    -- and the one-time transfer of helper state are separate operations.
    rec.clone_received = true
    local saved = clone_snapshot(old)
    if saved and not rec.clone_snapshot then rec.clone_snapshot = saved end
    if old.fluid_returns then
        local held = rec.fluid_returns or {}
        rec.fluid_returns = held
        for _, fluid in ipairs(old.fluid_returns) do
            held[#held + 1] = table.deepcopy(fluid) -- includes the internal gun destination
        end
    end
    if not rec.pending then restore_clone(rec) end
end

--- Drops broken records, adopts unknown wagons and removes orphan turrets.
local function reconcile()
    local list = storage.list
    for i = #list, 1, -1 do
        local rec = list[i]
        if not rec.wagon.valid then
            teardown(rec)
        elseif not rec.pending and not (rec.a and rec.a.valid and rec.b and rec.b.valid) then
            defer_helpers(rec)
        end
    end
    local units = storage.units
    for _, surface in pairs(game.surfaces) do
        for _, wagon in pairs(surface.find_entities_filtered({ name = WAGON })) do
            if not units[wagon.unit_number] then register(wagon) end
        end
        for _, turret in pairs(surface.find_entities_filtered({ name = TURRET })) do
            if not units[turret.unit_number] then turret.destroy() end
        end
    end
end

script.on_init(function()
    init_storage()
    load_prototypes()
    reconcile()
    sync_handlers()
end)

script.on_configuration_changed(function()
    init_storage()
    load_prototypes()
    reconcile()
    sync_handlers()
end)

script.on_load(function()
    if storage.list then sync_handlers() end
end)

-- Diagnostics: counts and the unit numbers of the wagons polled every tick.
remote.add_interface(MOD_DATA, {
    stats = function()
        local polled = {}
        for _, rec in pairs(storage.moving or {}) do polled[rec.id] = true end
        return {
            wagons = storage.list and #storage.list or 0,
            moving = storage.moving and #storage.moving or 0,
            live = live,
            polled = polled,
        }
    end,
})

local WAGON_FILTER = { { filter = "name", name = WAGON } }
script.on_event(ev.on_built_entity, on_built, WAGON_FILTER)
script.on_event(ev.on_robot_built_entity, on_built, WAGON_FILTER)
script.on_event(ev.on_space_platform_built_entity, on_built, WAGON_FILTER)
script.on_event(ev.script_raised_built, on_built, WAGON_FILTER)
script.on_event(ev.script_raised_revive, on_built, WAGON_FILTER)
script.on_event(ev.on_entity_cloned, on_cloned, { { filter = "name", name = WAGON }, { filter = "name", name = TURRET } })
script.on_event(ev.on_train_created, on_train_created)
