-- Each wagon has one tank. Storage 1 of a helper is its supply, storage 2
-- belongs to the gun. Never use an entity-wide insertion on the gun.
local M = {}
local MIN_TRANSFER = 1
local STEP = 16777216 -- FluidAmount uses 24 fractional bits in 2.1
local min, floor = math.min, math.floor

local function portion(fluid, amount)
    return {name = fluid.name, amount = amount, temperature = fluid.temperature}
end

local function give(entity, index, fluid, amount)
    if amount <= 0 then return 0 end
    return entity.add_fluid(index, portion(fluid, amount))
end

-- Only for fluid already removed, not for unfulfilled demand. Keep a refused
-- return across a save/load, and suspend new withdrawals until it has a home.
local function retain(rec, fluid, amount, ammo_side)
    if amount <= 0 then return end
    local held = rec.fluid_returns or {}
    rec.fluid_returns = held
    local entry = portion(fluid, amount)
    entry.ammo_side = ammo_side -- untagged entries, including old saves, are supply
    held[#held + 1] = entry
end

function M.flip(rec)
    rec.a, rec.b = rec.b, rec.a
    if not rec.fluid_returns then return end
    for _, entry in ipairs(rec.fluid_returns) do
        if entry.ammo_side then entry.ammo_side = entry.ammo_side == 'a' and 'b' or 'a' end
    end
end

local function return_to_tank(rec, fluid, amount)
    if amount > 0 then retain(rec, fluid, amount - give(rec.wagon, 1, fluid, amount)) end
end

-- A pump can fill the tank between a helper replacement and the next
-- service. Previously withdrawn fuel can still go directly to a compatible
-- gun's input. Never refill the internal ammo box outside snapshot restore.
local function feed_held(gun, fluid)
    local input = gun.get_fluid(1)
    if input and input.name ~= fluid.name then return end
    local free = gun.get_fluid_capacity(1) - (input and input.amount or 0)
    if free > 0 then fluid.amount = fluid.amount - give(gun, 1, fluid, min(free, fluid.amount)) end
end

local function settle(rec, fuels)
    local held = rec.fluid_returns
    if not held then return true end
    local supply_pending = false
    for i = #held, 1, -1 do
        local fluid = held[i]
        if not prototypes.fluid[fluid.name] then
            -- Removed prototypes cannot be passed to the engine.
            table.remove(held, i)
        elseif fluid.ammo_side then
            -- Retry a short restore only in the original gun's internal buffer.
            -- A filter or a smaller buffer must not stall supply to its sibling.
            local gun = rec[fluid.ammo_side]
            if gun.fluids_count >= 2 then
                fluid.amount = fluid.amount - give(gun, 2, fluid, fluid.amount)
                if fluid.amount <= 0 then table.remove(held, i) end
            end
        else
            local tank = rec.wagon.get_fluid(1)
            if not tank or tank.name == fluid.name then
                fluid.amount = fluid.amount - give(rec.wagon, 1, fluid, fluid.amount)
            end
            if fluid.amount > 0 and fuels[fluid.name] then
                feed_held(rec.a, fluid)
                if fluid.amount > 0 then feed_held(rec.b, fluid) end
            end
            if fluid.amount <= 0 then table.remove(held, i) else supply_pending = true end
        end
    end
    if #held == 0 then rec.fluid_returns = nil end
    return not supply_pending
end

function M.snapshot(turret)
    if not (turret and turret.valid) then return {} end
    return {fluid = turret.get_fluid(1), ammo = turret.fluids_count >= 2 and turret.get_fluid(2) or nil,
            health = turret.health}
end

-- Called on fresh helpers only. Do not copy a live gun's internal buffer into
-- its supply, where it could be counted a second time on the next service.
function M.restore(rec, turret, snapshot)
    if not snapshot then return end
    if snapshot.health then turret.health = snapshot.health end
    local function restore(index, fluid)
        if not fluid or not prototypes.fluid[fluid.name] then return end
        local restored = turret.fluids_count >= index and give(turret, index, fluid, fluid.amount) or 0
        retain(rec, fluid, fluid.amount - restored, index == 2 and (turret == rec.a and 'a' or 'b') or nil)
    end
    restore(1, snapshot.fluid)
    restore(2, snapshot.ammo)
end

-- A mod update may remove a fuel from the whitelist. An unrecognised input
-- can be drained into an empty or matching tank, never overwritten by a fill.
local function reclaim(rec, turret, fluid, tank)
    if tank and tank.name ~= fluid.name then return end
    local space = rec.wagon.get_fluid_capacity(1) - (tank and tank.amount or 0)
    if space <= 0 then return end
    local removed = turret.remove_fluid(1, min(space, fluid.amount))
    if not removed then return end
    local left = removed.amount - give(rec.wagon, 1, removed, removed.amount)
    if left > 0 then retain(rec, removed, left - give(turret, 1, removed, left)) end
end

local function need(turret, fluid, name, room)
    if fluid and fluid.name ~= name then return 0 end
    room = room or turret.get_fluid_capacity(1) - (fluid and fluid.amount or 0)
    return room >= MIN_TRANSFER and room or 0
end

function M.service(rec, fuels)
    local settled = settle(rec, fuels)
    local a, b, wagon = rec.a, rec.b, rec.wagon
    local fa, fb = a.get_fluid(1), b.get_fluid(1)
    local bad_a, bad_b = fa and not fuels[fa.name], fb and not fuels[fb.name]
    local room_a, room_b
    if not bad_a and not bad_b and fa and fb then
        room_a = a.get_fluid_capacity(1) - fa.amount
        if room_a < MIN_TRANSFER then
            room_b = b.get_fluid_capacity(1) - fb.amount
            if room_b < MIN_TRANSFER then return end
        end
    end
    local tank = wagon.get_fluid(1)
    if bad_a then reclaim(rec, a, fa, tank) end
    if bad_b then
        -- Only a preceding reclaim could have changed the tank since the read.
        local current = tank
        if bad_a then current = wagon.get_fluid(1) end
        reclaim(rec, b, fb, current)
    end
    -- A parked return can be blocked by obsolete fuel in both guns. Let
    -- that fuel flow back to a compatible tank before suspending withdrawals;
    -- the next service can then settle into the newly vacated inputs.
    if not settled then return end
    -- Reclaim cannot alter a tank that already contains an eligible fuel.
    if not tank or not fuels[tank.name] then return end
    -- Keep even a fraction of a different valid fuel until the gun consumes it.
    local na, nb = need(a, fa, tank.name, room_a), need(b, fb, tank.name, room_b)
    local total = na + nb
    if total == 0 then return end
    local drawn = wagon.remove_fluid(1, min(total, tank.amount))
    if not drawn or drawn.amount <= 0 then return end
    local share = nb == 0 and drawn.amount or floor(drawn.amount * na / total * STEP) / STEP
    local accepted = give(a, 1, drawn, share)
    -- Offer rejected fuel to the other gun, within its actual remaining demand.
    local second = give(b, 1, drawn, min(nb, drawn.amount - accepted))
    local remaining = drawn.amount - accepted - second
    if remaining > 0 and accepted == share and na > accepted then
        remaining = remaining - give(a, 1, drawn, min(na - accepted, remaining))
    end
    return_to_tank(rec, drawn, remaining)
end

return M
