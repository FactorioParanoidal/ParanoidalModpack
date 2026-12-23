-- BnL insurance: the first radar that scans a sector catches a BnL broadcast, then supply pods (iron chests with one
-- kind of items, sometimes advertising) fall near the radar at growing intervals, sometimes far off.
-- After the last pod, or once the end technology is researched, the insurance is cancelled by letter
-- and nothing is scheduled any more. The biologist gets a big bio farm the same way.
-- The pod contents are a draft (config.pods.contents) for agreement with the user.
local config = require("bnl-config")
local util = require("scripts.util")
local scheduler = require("scripts.scheduler")
local journal = require("scripts.journal")
local falling = require("scripts.falling")
local events = require("scripts.events")
local tags = require("scripts.tags")
local M = {}
local cfg = config.pods

local WARNING = 8 * 60
local CHEST = "iron-chest"
local wait_for_biofarm_site

local function state()
    return storage.bnl and storage.bnl.pods
end

function M.init()
    storage.bnl.pods = storage.bnl.pods or {index = 0, slots = {}}
end

local function generated(surface, p)
    return surface.is_chunk_generated({x = math.floor(p.x / 32), y = math.floor(p.y / 32)})
end

local function land_ok(surface, p)
    if not generated(surface, p) then return false end
    local tile = surface.get_tile(p.x, p.y)
    return tile.valid and not tile.collides_with("water_tile")
end

local function target_near(surface, center, range)
    for _ = 1, 25 do
        local p = util.add(center, util.vector(math.random(), util.float(range)))
        if land_ok(surface, p) then return p end
    end
    return nil
end

-- The severance roll belongs to the map, not to an arbitrary player. Use only
-- the original landing site or the surviving starliner, never stale coordinates
-- in a cleared world. Keep a separate copy of the exact unpaid balance.
local function pay(surface, position, stacks, chest)
    local s = state()
    if not s then return end
    if not (surface and surface.valid and position and generated(surface, position)) then
        local ship = storage.shipwreck and storage.shipwreck.ship
        if ship and ship.valid then
            surface, position = ship.surface, ship.position
        else
            surface, position = nil, nil
        end
    end
    local rest = {}
    for _, stack in ipairs(stacks) do
        local left = util.deliver(surface, position, stack.name, stack.count, stack.quality, chest)
        if left > 0 then rest[#rest + 1] = {name=stack.name, count=left, quality=stack.quality} end
    end
    s.owed = rest[1] and {stacks=rest, surface=surface and surface.index, position=position} or nil
end

function M.recover()
    local s = state()
    local debt = s and s.owed
    if debt then pay(debt.surface and game.get_surface(debt.surface), debt.position, debt.stacks) end
end

-- Only promised one-off deliveries have a fallback. Insurance drops still
-- consume their scheduled slot; a biofarm waits for its original recipient.
local function undelivered(surface, position, data)
    local recipient = data and data.recipient
    if recipient then
        if recipient.valid then wait_for_biofarm_site(recipient) end
        return
    end
    local stacks = data and data.items and data.items.stacks
    if stacks then pay(surface, position, stacks) end
end
falling.lost.pod = undelivered

-- Announces a pod and launches it after the warning; items = {name, min, max}, {list = {entries}}
-- or {stacks = {{name, count, quality}}} (a reward rolled in advance, scripts/loot.lua).
function M.drop(surface, center, items, range, message, recipient)
    if not (surface and surface.valid and center) then
        if items.stacks then pay(nil, nil, items.stacks) end
        return false
    end
    local target = target_near(surface, center, range or cfg.distance) or target_near(surface, center, {8, 30})
    if not target then
        if items.stacks then undelivered(surface, center, {items = items}) end
        return false
    end
    local launch = scheduler.due(game.tick + WARNING)
    falling.warn(surface, target, "pod", launch - game.tick + config.falling.flight + 30)
    falling.shadow(surface, target, "pod", launch + config.falling.flight)
    util.say({message or "bnl.pod-incoming", util.gps(target, surface)})
    scheduler.after(WARNING, "pod-launch", {surface = surface.index, target = target, items = items,
        recipient = recipient, player = recipient and recipient.index})
    falling.sound_before(surface, target, launch)
    return true
end

scheduler.handler("pod-launch", function(job)
    local recipient = job.recipient
    if recipient and not recipient.valid then return end
    local surface = game.get_surface(job.surface)
    local launched = surface and land_ok(surface, job.target)
        and falling.launch(surface, job.target, "pod", {items = job.items, recipient = recipient})
    if not launched then undelivered(surface, job.target, job) end
end)

falling.landers.pod = function(surface, position, data)
    local recipient = data and data.recipient
    if recipient and not recipient.valid then return end
    local spot = surface.find_non_colliding_position(CHEST, position, 6, 0.5)
    if not spot then return undelivered(surface, position, data) end
    util.clear(surface, util.area(spot, 1))
    local chest = surface.create_entity({name = CHEST, position = spot, force = recipient and recipient.force or "player",
        create_build_effect_smoke = false})
    if not chest then return undelivered(surface, position, data) end
    local items = data and data.items
    if items and items.stacks then
        pay(surface, spot, items.stacks, chest)
        items = nil
    end
    for _, entry in ipairs(items and (items.list or {items}) or {}) do
        if util.item_exists(entry[1]) then util.supply(chest, entry[1], util.int({entry[2], entry[3]})) end
    end
    if items and items[1] == "bnl-advertising-flyer" then
        util.say({"bnl.flyer-pod", {"bnl.flyer-" .. math.random(4)}, util.gps(spot, surface)})
    end
    local s = state()
    if s then
        local slot = tags.set(nil, chest.force, surface, spot, "pod", {type = "item", name = CHEST})
        s.slots[script.register_on_object_destroyed(chest)] = slot
    end
end

local function pick_contents()
    if math.random() < cfg.joke_chance and util.item_exists(cfg.joke[1]) then return cfg.joke end
    local list = {}
    for _, entry in ipairs(cfg.contents) do
        if util.item_exists(entry[1]) then list[#list + 1] = entry end
    end
    return list[1] and list[math.random(#list)] or nil
end

local function finish(key)
    local s = state()
    if s.ended then return end
    s.ended = true
    s.pause_left = nil
    scheduler.cancel("pod")
    events.refresh()
    if s.started then journal.add(key) end
end

local function cancelled()
    local force = util.player_force()
    local tech = force and force.technologies[cfg.end_technology]
    if not (tech and tech.researched) then return false end
    finish("insurance-cancelled")
    return true
end

scheduler.handler("pod", function()
    local s = state()
    if not s or s.ended or cancelled() then return end
    if not util.enabled("bnl-start-supply-pods") then s.pause_left = 1; return end
    local surface = game.get_surface(s.surface)
    if not surface then finish("insurance-end"); return end
    s.index = s.index + 1
    local contents = pick_contents()
    if contents then
        local far = math.random() < cfg.far_chance
        M.drop(surface, s.radar, contents, far and cfg.far_distance or cfg.distance, far and "bnl.pod-incoming-far" or nil)
    end
    -- the SOS of the distress beacon may add pods (s.bonus), they come at the last interval
    if s.index > #cfg.intervals + (s.bonus or 0) then
        finish("insurance-end")
    else
        scheduler.after(cfg.intervals[s.index] or cfg.intervals[#cfg.intervals], "pod")
    end
end)

-- The insurance starts: pods fall around `position` (the first radar or the distress beacon).
local function start(surface, position, key)
    if cancelled() then return end
    local s = state()
    s.started = true
    s.radar = util.pos(position)
    s.surface = surface.index
    journal.add(key, {util.gps(position, surface)})
    scheduler.after(util.int(cfg.first_delay), "pod")
end

local RADARS = {}
for _, name in ipairs(config.radars) do RADARS[name] = true end

-- The first radar sector scanned by a player radar starts the insurance: a radar only placed (no
-- power, taken apart at once) does not count. By name: the distress beacon (a radar that only
-- transmits, scripts/distress.lua) does not count either. Listened to only until the insurance has
-- started or ended.
local function on_scanned(event)
    local radar = event.radar
    local s = state()
    if not (s and radar and radar.valid and RADARS[radar.name]) then return end
    if s.started or s.ended or radar.force.name ~= "player" or not util.enabled("bnl-start-supply-pods") then return end
    start(radar.surface, radar.position, "insurance-start")
    events.refresh()
end

events.dynamic(defines.events.on_sector_scanned, on_scanned, function()
    local s = state()
    return s ~= nil and not s.started and not s.ended and util.enabled("bnl-start-supply-pods")
end)

-- Do not revoke an announced flight or stop the other kinds of pod.
events.on(defines.events.on_runtime_mod_setting_changed, function(event)
    local s = state()
    if event.setting ~= "bnl-start-supply-pods" or not s or s.ended then return end
    if s.started then
        if not util.enabled(event.setting) then
            local due = scheduler.cancel("pod")
            if due then s.pause_left = math.max(1, due - game.tick) end
        elseif s.pause_left and not cancelled() then
            scheduler.after(s.pause_left, "pod")
            s.pause_left = nil
        end
    end
    events.refresh()
end)

local function forget_surface(event)
    local s = state()
    if not s then return end
    if s.owed and s.owed.surface == event.surface_index then s.owed.surface, s.owed.position = nil, nil end
    if s.surface == event.surface_index and s.started then finish("insurance-end") end
end

events.on(defines.events.on_surface_cleared, forget_surface)
events.on(defines.events.on_surface_deleted, forget_surface)

-- The SOS reached BnL (scripts/distress.lua): the crash becomes an insurance case without a radar,
-- or an insurance already running owes `bonus` more pods. Nothing once the insurance has ended.
function M.sos(surface, position, bonus)
    local s = state()
    if not s or s.ended or not util.enabled("bnl-start-supply-pods") then return end
    if not s.started then
        start(surface, position, "insurance-sos")
        events.refresh()
        return
    end
    s.bonus = (s.bonus or 0) + bonus
    util.say({"bnl.insurance-bonus", bonus})
end

events.on(defines.events.on_research_finished, function(event)
    local s = state()
    if s and not s.ended and event.research.name == cfg.end_technology
        and event.research.force == util.player_force() then finish("insurance-cancelled") end
end)

-- The biologist's big bio farm, delivered near the player at config.pods.biofarm_tick.
function M.schedule_biofarm(player)
    if not util.item_exists(cfg.biofarm[1]) then return end
    scheduler.at(math.max(game.tick + 3600, util.landing_tick() + cfg.biofarm_tick), "pod-biofarm",
        {player = player.index, player_ref = player})
end

local function delivery_location(player)
    local body = util.body(player)
    if body and body.valid then return body.surface, body.position end
    -- A remote camera is never a delivery location, even when the underlying
    -- controller temporarily has no character (death or disconnection).
    return player.physical_surface, player.physical_position
end

wait_for_biofarm_site = function(player)
    local s = state()
    if not (s and player.valid) then return end
    local surface, center = delivery_location(player)
    s.biofarm_wait = s.biofarm_wait or {}
    s.biofarm_wait[player.index] = {player = player, surface = surface, position = util.pos(center)}
    events.refresh()
end

local function try_biofarm(player)
    local surface, center = delivery_location(player)
    if not M.drop(surface, util.pos(center), cfg.biofarm, {15, 35}, "bnl.pod-biofarm", player) then
        wait_for_biofarm_site(player)
    end
end

scheduler.handler("pod-biofarm", function(job)
    local player = game.get_player(job.player)
    if not (player and player.valid) or (job.player_ref and job.player_ref ~= player) then return end
    try_biofarm(player)
end)

-- A refused one-off drop waits for a new physical position/rejoin, without a
-- polling job or a second outstanding delivery.
local function retry_biofarm(event, joined)
    local s = state()
    local waiting = s and s.biofarm_wait
    local request = waiting and waiting[event.player_index]
    if not request then return end
    local player = game.get_player(event.player_index)
    if player and player.valid and player == request.player then
        local surface, center = delivery_location(player)
        if not joined and surface == request.surface and util.distance(center, request.position) < 8 then return end
        waiting[event.player_index] = nil
        try_biofarm(player)
    else
        waiting[event.player_index] = nil
    end
    events.refresh()
end

events.dynamic(defines.events.on_player_changed_position, retry_biofarm, function()
    local s = state()
    return s and s.biofarm_wait and next(s.biofarm_wait) ~= nil
end)
events.on(defines.events.on_player_joined_game, function(event)
    M.recover()
    retry_biofarm(event, true)
end)
events.on(defines.events.on_player_changed_surface, function(event) retry_biofarm(event, false) end)
events.on(defines.events.on_player_respawned, function(event) retry_biofarm(event, true) end)

function M.retire_biofarm(index)
    scheduler.cancel("pod-launch", function(job) return job and job.player == index end)
    local s = state()
    if s and s.biofarm_wait then
        s.biofarm_wait[index] = nil
        events.refresh()
    end
end

function M.on_destroyed(registration)
    local s = state()
    local slot = s and s.slots[registration]
    if slot then
        s.slots[registration] = nil
        tags.remove(slot)
    end
end

return M
