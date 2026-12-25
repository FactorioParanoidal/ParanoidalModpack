-- The ship keeps falling apart: for the first minutes stragglers come down around the crash site
-- from the west-south-west. The growing shadow warns a few seconds before, the roar of a low pass comes with the flight; the impact
-- (prototypes/bnl-falling.lua) damages the area and raises a script trigger, then a new wreck with
-- start loot and ammo lies there, often burning. Sometimes a piece aims at a player building.
-- The big piece closest to config.falling.recorder_tick carries the flight recorder.
-- BnL supply pods use the same flight (scripts/pods.lua registers a lander).
local config = require("bnl-config")
local shipwreck = require("shipwreck-config")
local util = require("scripts.util")
local quality = require("scripts.quality")
local scheduler = require("scripts.scheduler")
local start = require("scripts.start")
local fire = require("scripts.fire")
local events = require("scripts.events")
local tags = require("scripts.tags")
local flight = require("scripts.flight")
local journal = require("scripts.journal")
local M = {}
local cfg = config.falling

M.landers = {} -- kind -> function(surface, position, data)
M.lost = {} -- optional handler for a flight with no impact event

local RADIUS = {small = 2.5, medium = 3.5, big = 5, pod = 2}

function M.init()
    storage.bnl.falling = storage.bnl.falling or {incoming = {}}
end

local function not_wreck(name)
    if name == shipwreck.ship then return false end
    return shipwreck.wrecks[name] == nil
end

local function land_tile(surface, p)
    local tile = surface.get_tile(p.x, p.y)
    return tile.valid and not tile.collides_with("water_tile")
end

-- `must`: the piece carries the flight recorder, it has to land somewhere (more tries, then the
-- nearest land next to the ship).
local function pick_target(surface, must)
    local center = util.ship_position()
    if math.random() < cfg.target_building_chance then
        local found = surface.find_entities_filtered({position = center, radius = cfg.building_radius, force = "player",
            type = {"mining-drill", "furnace", "assembling-machine", "inserter", "lab", "boiler", "generator",
                "electric-pole", "transport-belt", "radar", "electric-energy-interface", "container"}, limit = 60})
        local list = {}
        for _, entity in pairs(found) do
            if not_wreck(entity.name) and entity.name ~= "bnl-captain-safe" then list[#list + 1] = entity end
        end
        if list[1] then return util.pos(list[math.random(#list)].position) end
    end
    for _ = 1, must and 200 or 20 do
        local p = util.add(center, util.vector(math.random(), util.float(cfg.distance)))
        if land_tile(surface, p) and util.distance(p, center) > 11 then return p end
    end
    if must then
        local spot = surface.find_non_colliding_position("crash-site-spaceship-wreck-big-1",
            util.add(center, util.vector(util.trail_angle() + 0.5, 20)), 40, 1)
        return spot and util.pos(spot) or util.add(center, {x = 0, y = 14})
    end
    return nil
end

-- The flight recorder must reach the players (its research is the only source of the safe code
-- digits B and N and the beacon names): when its piece is lost (falling debris switched off, no
-- projectile, no wreck) it lies in the starliner instead, or next to it while the starliner burns
-- (a burning starliner is locked). Where it lies is kept for the objectives window
-- (f.recorder_box: the container, f.recorder_drops: items on the ground).
local function announce_recorder(surface, position)
    tags.set("recorder", util.player_force(), surface, position, "recorder", {type = "item", name = "bnl-flight-recorder"})
    util.say({"bnl.recorder-signal", util.gps(position, surface)})
    journal.add("recorder-signal", {util.gps(position, surface)}, {silent = true})
end

local function recorder_fallback(surface)
    local f = storage.bnl.falling
    if f.recorder_landed or not util.item_exists("bnl-flight-recorder") then return end
    local ship = storage.shipwreck and storage.shipwreck.ship
    if ship and ship.valid then surface = ship.surface end
    local position = ship and ship.valid and ship.position or util.ship_position()
    if ship and ship.valid and not fire.is_burning(ship) and ship.insert({name = "bnl-flight-recorder", count = 1}) > 0 then
        f.recorder_box = ship
    else
        f.recorder_drops = surface.spill_item_stack({position = position, stack = {name = "bnl-flight-recorder", count = 1},
            enable_looted = true, allow_belts = false, use_start_position_on_failure = true})
        if not f.recorder_drops[1] then return end
    end
    f.recorder_landed = true
    announce_recorder(surface, position)
    log("zzzparanoidal-start-bnl: flight recorder placed at the starliner (its falling piece did not land)")
end

scheduler.handler("falling-recorder-check", function(job)
    local surface = game.get_surface(job.surface)
    if surface and storage.bnl and storage.bnl.falling then recorder_fallback(surface) end
end)

-- Red mark at the impact point for `ticks` (supply pods only; falling debris has none).
function M.warn(surface, target, kind, ticks)
    local radius = RADIUS[kind] or 3
    rendering.draw_circle({color = {r = 1, g = 0.15, b = 0.05, a = 0.85}, radius = radius, width = 4, filled = false,
        target = target, surface = surface, time_to_live = ticks, draw_on_ground = true})
    rendering.draw_circle({color = {r = 0.5, g = 0.05, b = 0.02, a = 0.35}, radius = radius, filled = true,
        target = target, surface = surface, time_to_live = ticks, draw_on_ground = true, blink_interval = 20})
    rendering.draw_sprite({sprite = "utility/warning_icon", target = target, surface = surface, time_to_live = ticks,
        x_scale = 0.8, y_scale = 0.8, blink_interval = 30})
end

-- Shadow of the coming piece over `target`: huge and faint at first, the real shadow at
-- `impact_tick`. One on_nth_tick handler animates all shadows and exists only while there are any.
local update_shadows

local function shadow_list()
    local f = storage.bnl and storage.bnl.falling
    return f and f.shadows
end

function M.shadow(surface, target, kind, impact_tick)
    local sprite = "bnl-falling-shadow-" .. kind
    local from = game.tick
    if impact_tick <= from or not helpers.is_valid_sprite_path(sprite) then return end
    local s0 = util.float(cfg.shadow_scale)
    local spin = kind == "pod" and 0 or (math.random() * 2 - 1) * cfg.shadow_spin
    local object = rendering.draw_sprite({sprite = sprite, target = target, surface = surface, x_scale = s0, y_scale = s0,
        orientation = spin % 1, tint = {0, 0, 0, cfg.shadow_alpha}, render_layer = "object",
        time_to_live = impact_tick - from + cfg.shadow_interval * 2})
    local f = storage.bnl.falling
    f.shadows = f.shadows or {}
    f.shadows[#f.shadows + 1] = {object = object, from = from, to = impact_tick, s0 = s0, spin = spin}
    if #f.shadows == 1 then script.on_nth_tick(cfg.shadow_interval, update_shadows) end
end

update_shadows = function(event)
    local list = shadow_list()
    local tick = event.tick
    local a0 = cfg.shadow_alpha
    for i = #list, 1, -1 do
        local sh = list[i]
        local object = sh.object
        if not object.valid then
            table.remove(list, i)
        else
            local t = math.min(1, (tick - sh.from) / (sh.to - sh.from))
            local s = 1 + (sh.s0 - 1) * (1 - t)
            local k = sh.s0 == 1 and t or (1 / s - 1 / sh.s0) / (1 - 1 / sh.s0)
            object.x_scale, object.y_scale = s, s
            object.color = {0, 0, 0, a0 + (1 - a0) * k}
            object.orientation = (sh.spin * (1 - t)) % 1
            if t >= 1 then table.remove(list, i) end -- the last frame stays until its time to live
        end
    end
    if not (list and list[1]) then script.on_nth_tick(cfg.shadow_interval, nil) end
end

function M.on_load()
    local list = shadow_list()
    if list and list[1] then script.on_nth_tick(cfg.shadow_interval, update_shadows) end
end

-- Sound of a coming piece at `target`, decided per player config.falling.sound_lead before
-- `launch_tick`: far players hear the roar of the low pass from then on, players within
-- near_distance hear the incoming shell whistle that ends at the impact (launch + flight).
function M.sound_before(surface, target, launch_tick)
    scheduler.at(math.max(game.tick + 1, launch_tick - cfg.sound_lead), "falling-sound",
        {surface = surface.index, target = target, impact = launch_tick + cfg.flight})
end

scheduler.handler("falling-sound", function(job)
    local surface = game.get_surface(job.surface)
    if not surface then return end
    local near = {}
    local limit = cfg.near_distance * cfg.near_distance
    for _, player in pairs(game.connected_players) do
        if player.surface == surface then
            local p = player.position
            local dx, dy = p.x - job.target.x, p.y - job.target.y
            if dx * dx + dy * dy <= limit then
                near[#near + 1] = player
            else
                player.play_sound({path = "bnl-falling-whistle", position = job.target})
            end
        end
    end
    if near[1] then
        scheduler.at(math.max(game.tick + 1, (job.impact or game.tick) - cfg.incoming_lead), "falling-incoming",
            {target = job.target, players = near, surface = job.surface})
    end
end)

scheduler.handler("falling-incoming", function(job)
    for _, ref in ipairs(job.players) do
        local player = ref
        if type(ref) == "number" then player = game.get_player(ref) end -- pre-update job
        if player and player.valid and player.connected and (not job.surface or player.surface_index == job.surface) then
            player.play_sound({path = "bnl-falling-incoming", position = job.target})
        end
    end
end)

-- Expire lost flights even if the last projectile never impacts. Normal
-- landings cancel this single outstanding deadline when the sky is clear.
local MAX_AGE = 3600
local function arm_expiry(f)
    if f.expiring or not f.incoming[1] then return end
    f.expiring = true
    scheduler.at(math.max(game.tick + 1, f.incoming[1].tick + MAX_AGE), "falling-expire")
end

scheduler.handler("falling-expire", function(_, tick)
    local f = storage.bnl and storage.bnl.falling
    if not f then return end
    f.expiring = nil
    local list = f.incoming
    while list[1] and list[1].tick + MAX_AGE <= tick do
        local rec = table.remove(list, 1)
        local lost = M.lost[rec.kind]
        if lost then lost(game.get_surface(rec.surface), rec.target, rec.data) end
    end
    arm_expiry(f)
end)

-- Projectile from the west-south-west onto `target`; `data` comes back to the lander.
function M.launch(surface, target, kind, data)
    local distance = cfg.source_distance
    local from = util.add(target, util.vector(util.trail_angle(), distance))
    if not surface.is_chunk_generated({x = math.floor(from.x / 32), y = math.floor(from.y / 32)}) then
        distance = 24
        from = util.add(target, util.vector(util.trail_angle(), distance))
    end
    local name = kind == "pod" and "bnl-supply-pod" or "bnl-falling-debris-" .. kind
    local projectile = surface.create_entity({name = name, position = from, target = target, force = "neutral",
        speed = distance / cfg.flight})
    if not projectile then return false end
    flight.start(projectile, from, target, kind, cfg.flight) -- the piece, its flame tail and smoke (not pods)
    local incoming = storage.bnl.falling.incoming
    incoming[#incoming + 1] = {target = target, surface = surface.index, kind = kind, data = data,
        projectile = projectile, tick = game.tick}
    arm_expiry(storage.bnl.falling)
    return true
end

function M.plan(surface)
    if not util.enabled("bnl-start-falling-debris") then
        recorder_fallback(surface)
        return
    end
    local n = util.int(cfg.count)
    if n < 1 then recorder_fallback(surface); return end
    local times = {}
    local landing = util.landing_tick()
    for i = 1, n do times[i] = landing + math.random(cfg.first_tick, cfg.last_tick) end
    table.sort(times)
    local weights = {{"small", cfg.sizes.small}, {"medium", cfg.sizes.medium}, {"big", cfg.sizes.big}}
    local sizes, recorder, best = {}, 1, math.huge
    for i, t in ipairs(times) do
        sizes[i] = util.weighted(weights, 2)[1]
        local d = math.abs(t - landing - cfg.recorder_tick)
        if d < best then best, recorder = d, i end
    end
    sizes[recorder] = "big"
    -- small pieces fall cfg.small_factor times as often; medium and big ones keep their number
    local small = 0
    for i = 1, #sizes do
        if sizes[i] == "small" then small = small + 1 end
    end
    for _ = 1, math.floor(small * ((cfg.small_factor or 1) - 1) + 0.5) do
        times[#times + 1] = landing + math.random(cfg.first_tick, cfg.last_tick)
        sizes[#sizes + 1] = "small"
    end
    local ends, recorder_impact = 0, nil
    for i, t in ipairs(times) do
        local warning = math.max(game.tick + 1, t - cfg.warning)
        scheduler.at(warning, "falling-warn", {kind = sizes[i], surface = surface.index, recorder = i == recorder or nil})
        -- Warning and launch are both dispatched on scheduler boundaries.
        local impact = scheduler.due(scheduler.due(warning) + cfg.warning - cfg.flight) + cfg.flight
        if i == recorder then recorder_impact = impact end
        ends = math.max(ends, impact)
    end
    scheduler.at(recorder_impact + 60 * 60, "falling-recorder-check", {surface = surface.index})
    storage.bnl.falling.ends = ends
    storage.bnl.falling.origin_surface = surface.index
end

-- Consume all-clear jobs already queued in older saves without announcing the hidden timer.
scheduler.handler("falling-over", function() end)

scheduler.handler("falling-warn", function(job, tick)
    local surface = game.get_surface(job.surface)
    if not surface then return end
    local target = pick_target(surface, job.recorder)
    if not target then return end
    job.target = target
    local launch = scheduler.due(tick + cfg.warning - cfg.flight)
    M.shadow(surface, target, job.kind, launch + cfg.flight)
    -- small pieces fall silently, medium ones are announced, big ones with the impact point
    if job.kind == "big" then
        util.say({"bnl.falling-warning", {"bnl.falling-size-" .. job.kind}, util.gps(target, surface)})
    elseif job.kind == "medium" then
        util.say(util.joke("falling-warning-medium"))
    end
    scheduler.at(tick + cfg.warning - cfg.flight, "falling-launch", job)
    M.sound_before(surface, target, launch)
end)

scheduler.handler("falling-launch", function(job)
    local surface = game.get_surface(job.surface)
    if surface then M.launch(surface, job.target, job.kind, {recorder = job.recorder}) end
end)

local function cargo(state, wreck, kind)
    local picks = cfg.picks[kind]
    local inventory = wreck.get_inventory(defines.inventory.chest)
    if not (picks and inventory) then return end
    for _ = 1, util.int(picks) do
        local entry = cfg.cargo[math.random(#cfg.cargo)]
        if util.item_exists(entry[1]) then
            local count = util.int({entry[2], entry[3]})
            util.supply(wreck, entry[1], count, quality.of(state, entry[1]), inventory)
        end
    end
end

-- A straggler lands: a new start wreck with loot and ammo, often on fire.
local function land_debris(surface, position, kind, data)
    local names = {}
    for _, name in ipairs(cfg.names[kind] or {}) do
        if util.entity_exists(name) then names[#names + 1] = name end
    end
    if not names[1] then return end
    if data and data.recorder then
        -- the recorder needs a container
        local containers = {}
        for _, name in ipairs(names) do
            if prototypes.entity[name].type == "container" then containers[#containers + 1] = name end
        end
        if containers[1] then names = containers end
    end
    local name = names[math.random(#names)]
    local spot = surface.find_non_colliding_position(name, position, 8, 0.5) or position
    util.clear(surface, util.area(spot, 2))
    local wreck = surface.create_entity({name = name, position = spot, force = "neutral", create_build_effect_smoke = false})
    if not wreck then return end
    local state = storage.shipwreck
    if state then
        start.mark(state, wreck)
        if wreck.type == "container" then cargo(state, wreck, kind) end
    end
    local f = storage.bnl.falling
    if data and data.recorder and wreck.type == "container" and not f.recorder_landed then
        if wreck.insert({name = "bnl-flight-recorder", count = 1}) > 0 then
            f.recorder_box = wreck
        else
            f.recorder_drops = surface.spill_item_stack({position = wreck.position, stack = {name = "bnl-flight-recorder", count = 1},
                enable_looted = true, allow_belts = false})
        end
        if not f.recorder_box and not (f.recorder_drops and f.recorder_drops[1]) then return end
        f.recorder_landed = true
        -- the piece with the recorder survives the blasts and impacts around it and never burns: it
        -- is not tracked by the fire (no hazardous cargo, nothing can set it alight)
        wreck.destructible = false
        announce_recorder(surface, wreck.position)
        return
    end
    local rec = fire.track(wreck, true)
    if rec and math.random() < cfg.ignite_chance then fire.ignite(rec) end
end

for _, kind in ipairs({"small", "medium", "big"}) do
    M.landers[kind] = function(surface, position, data) land_debris(surface, position, kind, data) end
end

local function on_trigger(event)
    local id = event.effect_id
    if id:sub(1, 11) ~= "bnl-impact-" then return end
    local kind = id:sub(12)
    local surface = game.get_surface(event.surface_index)
    local position = event.target_position or event.source_position
    if not (surface and position) then return end
    local f = storage.bnl and storage.bnl.falling
    if not (f and f.incoming and M.landers[kind]) then return end
    -- Two pieces of one size can be aimed at neighbouring buildings. Prefer
    -- the actual projectile, then the closest fresh target (FIFO on ties).
    local best, distance
    for i, rec in ipairs(f.incoming) do
        if rec.surface == event.surface_index and rec.kind == kind and event.tick < rec.tick + MAX_AGE then
            if rec.projectile and rec.projectile == event.source_entity then best = i; break end
            local dx, dy = rec.target.x - position.x, rec.target.y - position.y
            local d2 = dx * dx + dy * dy
            if math.abs(dx) < 2 and math.abs(dy) < 2 and (not distance or d2 < distance) then
                best, distance = i, d2
            end
        end
    end
    if not best then return end
    local data = table.remove(f.incoming, best).data
    if f.incoming[1] then
        arm_expiry(f)
    elseif f.expiring then
        f.expiring = nil
        scheduler.cancel("falling-expire")
    end
    if kind ~= "pod" then
        -- no position: every player hears it at full volume, however far the piece fell
        game.play_sound({path = kind == "small" and "bnl-impact-boom-small" or "bnl-impact-boom-big", volume_modifier = 1})
    end
    local lander = M.landers[kind]
    if lander then lander(surface, position, data) end
end

events.on(defines.events.on_script_trigger_effect, on_trigger)

local terrain_jobs = {['falling-warn']=true, ['falling-launch']=true, ['falling-sound']=true,
    ['falling-incoming']=true, ['falling-recorder-check']=true, ['pod-launch']=true}
local function forget_surface(event)
    local f = storage.bnl and storage.bnl.falling
    if not f then return end
    local index = event.surface_index
    local retired = scheduler.take_surface(index, terrain_jobs)
    local lost_pods = {}
    for _, job in ipairs(retired) do
        if job.kind == 'pod-launch' then lost_pods[#lost_pods + 1] = job.data end
        if job.kind == 'falling-warn' or job.kind == 'falling-launch' then f.ends = game.tick end
    end
    if f.origin_surface == index then f.ends = game.tick end
    for i = #f.incoming, 1, -1 do
        local rec = f.incoming[i]
        if rec.surface == index then
            table.remove(f.incoming, i)
            if rec.kind == 'pod' and rec.data then lost_pods[#lost_pods + 1] = rec.data end
        end
    end
    if not f.incoming[1] and f.expiring then
        f.expiring = nil
        scheduler.cancel('falling-expire')
    end
    -- Pass no coordinates to the fallback: these now belong to other terrain.
    if M.lost.pod then
        for _, data in ipairs(lost_pods) do M.lost.pod(nil, nil, data) end
    end
end

events.on(defines.events.on_surface_deleted, forget_surface)
events.on(defines.events.on_surface_cleared, forget_surface)

return M
