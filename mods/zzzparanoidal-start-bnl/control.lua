-- PARANOIDAL: Start with BnL. The start crash supplies (scripts/start.lua, mining.lua, quality.lua,
-- generator.lua) and the BnL start content built on them. All event handlers go through
-- scripts/events.lua (one handler per event), timed work through scripts/scheduler.lua (one
-- on_nth_tick only while something is queued). Content starts only on a new map.
local config = require("bnl-config")
local events = require("scripts.events")
local scheduler = require("scripts.scheduler")
local start = require("scripts.start")
local mining = require("scripts.mining")
local cargo = require("scripts.cargo")
local generator = require("scripts.generator")
local journal = require("scripts.journal")
local tags = require("scripts.tags")
local fire = require("scripts.fire")
local falling = require("scripts.falling")
local trail = require("scripts.trail")
local pods = require("scripts.pods")
local professions = require("scripts.professions")
local anomalies = require("scripts.anomalies")
local scrap = require("scripts.scrap")
local safe = require("scripts.safe")
local turret = require("scripts.turret")
local capsules = require("scripts.capsules")
local distress = require("scripts.distress")
local intro = require("scripts.intro")
local util = require("scripts.util")
local geology = require("scripts.geology")
local goals = require("scripts.goals")
local loot = require("scripts.loot")
require("scripts.recorder")
require("scripts.reactor")
require("scripts.douse")
local update_tick -- the 5-tick handler switch, defined below

local function state()
    local s = storage.shipwreck
    if not s then
        s = {qualities = {}, start = {}, targets = {}}
        storage.shipwreck = s
    end
    return s
end

-- BnL start content of a new map.
local function bnl_init()
    storage.bnl = {queue = {}}
    storage.bnl.trail_angle = config.entry_angle + (math.random() * 2 - 1) * config.trail.angle_deviation
    journal.init()
    tags.init()
    fire.init()
    falling.init()
    trail.init()
    pods.init()
    professions.init()
    anomalies.init()
    distress.init()
    intro.init()
    goals.init()
    loot.init() -- the safe and the severance pay are fixed from the map seed now
    -- without the debris trail there are no antenna parts: no beacon recipe to stare at
    local recipe = not util.enabled("bnl-start-debris-trail") and game.forces.player.recipes["bnl-distress-beacon"]
    if recipe then recipe.enabled = false end
    local surface = game.surfaces.nauvis
    if surface then trail.plan(surface) end
end

-- The ship and debris are filled: wrecks get ammo and can burn, the rest of the crash site appears.
start.on_ready = function(shipwreck, ship, wrecks)
    util.ship_decal(ship)
    if not storage.bnl then return end
    storage.bnl.landing_tick = game.tick
    local surface = ship.surface
    -- No start wreck next to the BnL logo on the hull: its fire would cover the logo. Their cargo
    -- goes into the ship.
    local decal = util.add(ship.position, util.pos(config.ship_decal.offset))
    local kept = {}
    for _, wreck in ipairs(wrecks) do
        if wreck.valid and wreck ~= ship and util.distance(wreck.position, decal) < config.ship_decal.clear_radius then
            local inventory = wreck.get_inventory(defines.inventory.chest)
            local target = ship.get_inventory(defines.inventory.chest)
            if inventory then
                for i = 1, #inventory do
                    local stack = inventory[i]
                    if stack.valid_for_read and target then target.transfer_from_stack(stack) end
                    if stack.valid_for_read then cargo.unload(shipwreck, surface, ship.position, stack) end
                end
            end
            if inventory and not inventory.is_empty() then
                kept[#kept + 1] = wreck
            else
                wreck.destroy()
            end
        elseif wreck.valid then
            kept[#kept + 1] = wreck
        end
    end
    wrecks = kept
    -- The starliner and the wrecks that came down in flames burn from now on, the others can catch
    -- fire from a fire next to them (scripts/fire.lua).
    fire.start(ship, wrecks)
    local placed = scrap.place(surface)
    log("zzzparanoidal-start-bnl: scrap tiles " .. placed .. ", anomaly " .. tostring(storage.bnl.anomaly and storage.bnl.anomaly.name))
    safe.place(surface)
    turret.place(surface, shipwreck)
    falling.plan(surface)
    anomalies.start(surface, ship.valid and ship.position)
    local list = {}
    for _, wreck in ipairs(wrecks) do
        if wreck.valid and wreck ~= ship then list[#list + 1] = wreck end
    end
    storage.bnl.start_wrecks = list -- the start wrecks without later debris (the guard's ammo)
    professions.on_start_ready()
    geology.on_start_ready()
    -- without professions every player of the landing gets the water now
    if not professions.enabled() then
        for _, player in pairs(game.players) do professions.give_water(player) end
    end
    goals.on_landing(professions.enabled())
    events.refresh()
end

script.on_init(function()
    start.init(state())
    generator.refresh()
    if game.tick < 2 then bnl_init() end
    update_tick()
    scheduler.on_init()
    events.refresh()
end)

script.on_configuration_changed(function()
    local s = state()
    util.ship_decal(s.ship) -- maps started before the logo (2.0.0) get it on the starliner too
    generator.refresh()
    professions.migrate()
    pods.recover()
    fire.refresh_tooltips()
    events.refresh()
end)

script.on_load(function()
    update_tick()
    scheduler.on_load()
    falling.on_load()
    events.refresh()
end)

-- A recycled player index must not inherit any pending personal delivery.
local player_jobs = {
    ["capsule-kit"] = true, ["profession-probation"] = true, ["pod-biofarm"] = true,
    ["goals-brief-fire"] = true, ["pod-launch"] = true,
}
local function retire_player(index)
    if not storage.bnl then return end
    scheduler.cancel(player_jobs, function(job) return job and job.player == index end)
    pods.retire_biofarm(index)
    professions.retire(index)
    goals.retire(index)
    journal.retire(index)
    local fires = storage.bnl.fire
    if fires and fires.hot then fires.hot[index] = nil end
end

events.on(defines.events.on_player_removed, function(event)
    retire_player(event.player_index)
    local s = storage.shipwreck
    if s and s.watch then s.watch[event.player_index] = nil end
    update_tick()
end)

events.on(defines.events.on_player_created, function(event)
    -- Older maps may already contain an abandoned record under a newly assigned index.
    retire_player(event.player_index)
    start.on_player_created(state(), event)
    update_tick()
    local player = game.get_player(event.player_index)
    if not (player and storage.bnl) then return end
    capsules.on_player_created(player)
    -- without professions a player joining after the landing gets the water at once
    if storage.bnl.landing_tick and not professions.enabled() then
        professions.give_water(player)
        if fire.active() then goals.brief(player) end
    end
    intro.on_player_created(player)
end)

events.on(defines.events.on_player_joined_game, function(event)
    local player = game.get_player(event.player_index)
    if player then professions.on_joined(player) end
    local s = storage.shipwreck
    if s and s.mining_cargo then mining.recover_cargo(s) end
end)

-- Every 5 ticks: the start fill tolerates the delay and the wreck selection lag (83 ms) is invisible.
-- Registered only while needed: the start fill is pending, a player points at a wreck (selection
-- event) or a pickaxe target exists. The rest of the game it costs nothing.
local TICK = 5
local tick_on = false
local tick_handler
update_tick = function()
    local s = storage.shipwreck
    local want = s ~= nil and (s.fill_tick ~= nil or next(s.targets) ~= nil or (s.watch ~= nil and next(s.watch) ~= nil))
    if want ~= tick_on then
        tick_on = want
        script.on_nth_tick(TICK, want and tick_handler or nil)
    end
end
tick_handler = function(event)
    local s = storage.shipwreck
    if s then
        start.on_tick(s, event.tick)
        mining.on_tick(s)
    end
    update_tick()
end

events.dynamic(defines.events.on_selected_entity_changed, function(event)
    local s = storage.shipwreck
    if s and mining.on_selected(s, event) then update_tick() end
end, function() return storage.shipwreck ~= nil end)

local mined_filters = mining.filters()
if not mined_filters[1] then mined_filters = nil end
local function on_mined(event) mining.on_mined(state(), event) end
events.on(defines.events.on_player_mined_entity, on_mined, mined_filters)
events.on(defines.events.on_robot_mined_entity, on_mined, mined_filters)
events.on(defines.events.on_space_platform_mined_entity, on_mined, mined_filters)
events.on(defines.events.on_pre_player_mined_item, function(event)
    mining.on_pre_player_mined(state(), event)
end, mined_filters)

events.on(defines.events.on_object_destroyed, function(event)
    local s = storage.shipwreck
    if s then mining.on_destroyed(s, event) end
    if storage.bnl then
        local registration = event.registration_number
        fire.on_destroyed(registration)
        pods.on_destroyed(registration)
        turret.on_destroyed(registration)
        trail.on_destroyed(registration)
    end
end)

local built_filters = generator.filters()
if built_filters then
    for _, name in ipairs({"on_built_entity", "on_robot_built_entity", "on_space_platform_built_entity", "script_raised_built", "script_raised_revive"}) do
        events.on(defines.events[name], generator.on_built, built_filters)
    end
    events.on(defines.events.on_entity_cloned, generator.on_built, built_filters)
end

events.install()
