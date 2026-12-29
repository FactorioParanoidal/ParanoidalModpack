-- Debris trail: the ship broke up while coming in from the west-south-west. Small debris lies along
-- the line, the detached compartments further out, the previous expedition aside. Every object is
-- placed when the 3x3 chunks around it are generated (requested at once); the chunk handler is
-- registered only while something waits; the object itself comes a scheduler pass later, after the
-- ruins mods have spawned their ruins on those chunks (AbandonedRuins clears the whole area of a
-- ruin of every entity on the tick after the chunk generation; plain ruins start at 400 tiles from
-- spawn, the hydroponics and everything further out was lost that way). Compartments send an emergency beacon (a chart tag whose
-- icon shows what is useful there now); the flight recorder tells their story.
local config = require("bnl-config")
local util = require("scripts.util")
local quality = require("scripts.quality")
local events = require("scripts.events")
local reactor = require("scripts.reactor")
local tags = require("scripts.tags")
local scheduler = require("scripts.scheduler")
local M = {}
local cfg = config.trail

local function state()
    return storage.bnl.trail
end

function M.init()
    storage.bnl.trail = storage.bnl.trail or {objects = {}, waiting = {}, next_id = 0, placed = {}}
end

local function chunk_of(p)
    return math.floor(p.x / 32), math.floor(p.y / 32)
end

-- Initial placement subscribes to every missing chunk. A wake-up only
-- needs the first gap: subscriptions to the remaining chunks already exist.
local function ready(surface, p, waiting, id)
    local cx, cy = chunk_of(p)
    local chunk, complete = {}, true
    for dx = -1, 1 do
        for dy = -1, 1 do
            chunk.x, chunk.y = cx + dx, cy + dy
            if not surface.is_chunk_generated(chunk) then
                if not waiting then return false end
                complete = false
                local key = chunk.x .. ":" .. chunk.y
                local list = waiting[key]
                if not list then
                    list = {}
                    waiting[key] = list
                end
                list[#list + 1] = id
            end
        end
    end
    return complete
end

local place -- forward

-- Placed at the next scheduler pass (at least 2 ticks later): the ruins of its chunks are there.
local function place_later(obj)
    obj.placing = true
    scheduler.after(2, "trail-place", {id = obj.id})
end

scheduler.handler("trail-place", function(job)
    local t = storage.bnl and storage.bnl.trail
    local obj = t and t.objects[job.id]
    if obj then place(obj) end
end)

local function queue(surface, obj)
    local t = state()
    t.next_id = t.next_id + 1
    obj.id = t.next_id
    obj.surface = surface.index
    t.objects[obj.id] = obj
    if ready(surface, obj.position, t.waiting, obj.id) then
        place_later(obj)
    else
        surface.request_to_generate_chunks(obj.position, 1)
    end
end
M.queue = queue

local function point(origin, angle, distance, side)
    local along = util.vector(angle, distance)
    local across = util.vector(angle + 0.25, side)
    return {x = origin.x + along.x + across.x, y = origin.y + along.y + across.y}
end

function M.plan(surface)
    local origin = util.ship_position()
    local angle = util.trail_angle()
    if util.enabled("bnl-start-debris-trail") then
        local length = util.int(cfg.debris_to)
        local d = cfg.debris_from
        while d < length do
            local side = util.float(cfg.debris_side) * (math.random() < 0.5 and -1 or 1)
            local name = util.weighted(cfg.debris, 2)[1]
            if util.entity_exists(name) then
                queue(surface, {kind = "debris", name = name, position = point(origin, angle, d, side)})
            end
            d = d + util.int(cfg.debris_step)
        end
        for _, spec in ipairs(cfg.compartments) do
            queue(surface, {kind = "compartment", key = spec.key,
                position = point(origin, angle, util.int(spec.distance), util.float(spec.side))})
        end
    end
    local e = config.expedition
    local away = angle + e.min_angle + math.random() * (1 - 2 * e.min_angle)
    queue(surface, {kind = "expedition", angle = away, position = util.add(origin, util.vector(away, util.int(e.distance)))})
    events.refresh()
end

local function fill(entity, items)
    local inventory = entity.get_inventory(defines.inventory.chest)
    local state_ = storage.shipwreck
    for _, entry in ipairs(items or {}) do
        local name = entry[1]
        if util.item_exists(name) then
            local q = entry.quality
            if q and not prototypes.quality[q] then q = "normal" end
            if not q then q = state_ and quality.of(state_, name) or "normal" end
            if name:sub(1, 4) == "bnl-" then q = "normal" end
            util.supply(entity, name, util.int({entry[2], entry[3]}), q, inventory)
        end
    end
end

local function spec_of(key)
    for _, spec in ipairs(cfg.compartments) do
        if spec.key == key then return spec end
    end
end

local DIRECTIONS = {{3, 0}, {-3, 0}, {0, 3}, {0, -3}}
local function shore(surface, p)
    local tiles = surface.find_tiles_filtered({position = p, radius = cfg.water_search, collision_mask = "water_tile", limit = 600})
    local best, best_d
    for _, tile in pairs(tiles) do
        local tp = tile.position
        local land = false
        for _, o in ipairs(DIRECTIONS) do
            local near = surface.get_tile(tp.x + o[1], tp.y + o[2])
            if near.valid and not near.collides_with("water_tile") then
                land = true
                break
            end
        end
        if land then
            local d = (tp.x - p.x) ^ 2 + (tp.y - p.y) ^ 2
            if not best_d or d < best_d then best, best_d = tp, d end
        end
    end
    return best and {x = best.x + 0.5, y = best.y + 0.5} or nil
end

-- No lake within reach: the bay dug a crater and ground water filled it. The bay lies at the edge
-- (deep water behind it, shallow water around it), so it can be reached from the dry side.
local function crater_pond(surface, p)
    if not (prototypes.tile.water and prototypes.tile["water-shallow"]) then return nil end
    local center = util.add(p, util.vector(math.random(), 4))
    local r = 6 + 2 * math.random()
    local phase = math.random() * 2 * math.pi
    -- no tile of the pond under anything that is not cleared below (another compartment, a wreck,
    -- the expedition): set_tiles would remove it as colliding
    local keep, natural = {}, {}
    for _, entity in pairs(surface.find_entities_filtered({position = center, radius = r + 6})) do
        local kind = entity.type
        if kind == "resource" or kind == "tree" or (kind == "simple-entity" and entity.prototype.count_as_rock_for_filtered_deconstruction) then
            natural[#natural + 1] = entity
        else
            keep[#keep + 1] = entity.bounding_box
        end
    end
    local function covered(x, y)
        for _, box in ipairs(keep) do
            if x + 1 > box.left_top.x and x < box.right_bottom.x and y + 1 > box.left_top.y and y < box.right_bottom.y then
                return true
            end
        end
        return false
    end
    local tiles, submerged = {}, {}
    for x = math.floor(center.x - r - 1), math.ceil(center.x + r + 1) do
        for y = math.floor(center.y - r - 1), math.ceil(center.y + r + 1) do
            local dx, dy = x + 0.5 - center.x, y + 0.5 - center.y
            local edge = r * (0.85 + 0.15 * math.sin(math.atan2(dy, dx) * 3 + phase))
            local d = math.sqrt(dx * dx + dy * dy) / edge
            if d <= 1 and not covered(x, y) then
                tiles[#tiles + 1] = {name = d < 0.55 and "water" or "water-shallow", position = {x, y}}
                submerged[x] = submerged[x] or {}
                submerged[x][y] = true
            end
        end
    end
    if not tiles[1] then return nil end
    for _, entity in ipairs(natural) do
        if entity.valid then
            local point = entity.position
            local column = submerged[math.floor(point.x)]
            if column and column[math.floor(point.y)] then entity.destroy() end
        end
    end
    -- Tile correction must not delete an existing ship part or player structure.
    surface.set_tiles(tiles, true, false, true, false)
    return p
end

local function guard(surface, center)
    -- Scripted guards bypass autoplace; the no-enemies preset disables the enemy-base control.
    local map_gen = surface.map_gen_settings
    local enemy_base = map_gen.autoplace_controls["enemy-base"]
    if map_gen.no_enemies_mode or (enemy_base and enemy_base.size == 0) then return end

    local g = cfg.guard
    for _, part in ipairs({g.spawner, g.worms}) do
        local name = part[1]
        if util.entity_exists(name) then
            for _ = 1, part[2] do
                local p = util.add(center, util.vector(math.random(), util.float({part[3], part[4]})))
                local spot = surface.find_non_colliding_position(name, p, 10, 1)
                if spot then surface.create_entity({name = name, position = spot, force = "enemy"}) end
            end
        end
    end
end

-- Map icon of a compartment by what is useful there now (icons only, no names: user decision
-- 2026-10-26): the reactor shows radiation while it stands, the hydroponics a seedling while
-- something is left, the others the antenna part while it lies inside; an emptied or gone
-- compartment a check mark, the blown-up reactor the antenna part until it is picked up.
local PART = "bnl-antenna-part"
local CHECK = {type = "virtual", name = "signal-check"}

local function signal(kind, name, fallback)
    local list = kind == "virtual" and prototypes.virtual_signal or prototypes.item
    if list[name] then return {type = kind, name = name} end
    return fallback
end

local function part_drops_left()
    for _, drop in ipairs(storage.bnl.antenna_drops or {}) do
        if drop.valid then return true end
    end
    return false
end

local function icon_of(key, entity)
    local alive = entity and entity.valid
    if key == "reactor" then
        local part = signal("item", PART, CHECK)
        -- hot: radiation; cold: the part inside is waiting to be taken apart
        if alive then
            local rec = storage.bnl.reactor
            if rec and rec.cold then return part end
            return signal("virtual", "signal-radioactivity", part)
        end
        return part_drops_left() and part or CHECK
    end
    local inventory = alive and entity.get_inventory(defines.inventory.chest)
    if key == "hydroponics" then
        if inventory and not inventory.is_empty() then return signal("item", "seedling", CHECK) end
        return CHECK
    end
    if inventory and inventory.get_item_count(PART) > 0 then return signal("item", PART, CHECK) end
    return CHECK
end

local function tag_compartment(key, entity, icon)
    local t = state()
    local position = entity.valid and entity.position or (t.positions and t.positions[key])
    if not position then return end
    local force = util.player_force()
    local surface = entity.valid and entity.surface or game.get_surface(t.surfaces and t.surfaces[key] or 1)
    if not surface then return end
    icon = icon or icon_of(key, entity)
    t.icons = t.icons or {}
    t.icons[key] = icon.name
    tags.set("compartment-" .. key, force, surface, position, key, icon)
end

-- Map icons follow the compartments (the objectives refresh, a cooled or blown-up reactor, a
-- compartment taken apart); a tag is replaced only when its icon changes.
function M.update_tags()
    local t = storage.bnl and storage.bnl.trail
    if not t then return end
    t.icons = t.icons or {}
    for key, entity in pairs(t.placed) do
        if key ~= "expedition" and (entity.valid or (t.positions and t.positions[key])) then
            if entity.valid and not (t.regs and t.regs[key]) then
                -- compartments placed before the icons followed them
                t.regs = t.regs or {}
                t.regs[key] = script.register_on_object_destroyed(entity)
                t.positions = t.positions or {}
                t.positions[key] = util.pos(entity.position)
                t.surfaces = t.surfaces or {}
                t.surfaces[key] = entity.surface.index
            end
            local icon = icon_of(key, entity)
            if t.icons[key] ~= icon.name then tag_compartment(key, entity, icon) end
        end
    end
end

reactor.on_change = M.update_tags

-- A compartment is gone (taken apart or destroyed): its icon becomes a check mark.
function M.on_destroyed(registration)
    local t = storage.bnl and storage.bnl.trail
    if not (t and t.regs) then return end
    for key, reg in pairs(t.regs) do
        if reg == registration then
            t.regs[key] = nil
            local died = t.died and t.died[key]
            log(string.format("zzzparanoidal-start-bnl: %s at %s gone at tick %d: %s", key,
                serpent.line(t.positions and t.positions[key]), game.tick,
                died or "taken apart or removed by a script (ruins clear their area this way)"))
            if key ~= "expedition" then M.update_tags() end
            return
        end
    end
end

-- Who killed a trail object (the log line of on_destroyed names it).
local KEY_OF = {["bnl-old-expedition"] = "expedition"}
for _, spec in ipairs(cfg.compartments) do KEY_OF[spec.name] = spec.key end
local died_filter = {}
for name in pairs(KEY_OF) do died_filter[#died_filter + 1] = {filter = "name", name = name} end
events.on(defines.events.on_entity_died, function(event)
    local entity = event.entity
    local key = entity and entity.valid and KEY_OF[entity.name]
    local t = key and storage.bnl and storage.bnl.trail
    if not (t and t.placed[key] == entity) then return end
    t.died = t.died or {}
    local cause = event.cause
    t.died[key] = "died, cause " .. (cause and cause.valid and (cause.name .. " of " .. cause.force.name) or "unknown")
        .. ", damage " .. (event.damage_type and event.damage_type.name or "?")
end, died_filter)

local COMPARTMENT_TRIES = 20
local COMPARTMENT_STEP = 48 -- tiles further out along the trail per try

local function place_compartment(surface, obj)
    local spec = spec_of(obj.key)
    local name = spec and spec.name
    if not (name and util.entity_exists(name)) then return end
    local p = obj.position
    local water = spec.water and shore(surface, p)
    if water then p = water end
    util.clear(surface, util.area(p, 8))
    if spec.water and not water then water = crater_pond(surface, p) end
    local spot = water or surface.find_non_colliding_position(name, p, 30, 1)
    if not spot then
        -- water all around (a lake or sea): further out along the trail, on land; the old drop in
        -- place only when there is no land after every try (the antenna parts must stay in the game)
        obj.tries = (obj.tries or 0) + 1
        if obj.tries <= COMPARTMENT_TRIES then
            queue(surface, {kind = "compartment", key = obj.key, tries = obj.tries,
                position = util.add(p, util.vector(util.trail_angle(), COMPARTMENT_STEP))})
            events.refresh()
            return
        end
        log("zzzparanoidal-start-bnl: no land for the " .. obj.key .. " compartment, placed in the water")
        spot = p
    end
    local entity = surface.create_entity({name = name, position = spot,
        force = obj.key == "reactor" and "player" or "neutral", create_build_effect_smoke = false})
    if not entity then return end
    if spec.items then fill(entity, spec.items) end
    if spec.guard then guard(surface, entity.position) end
    if obj.key == "reactor" then reactor.setup(entity) end
    local t = state()
    t.placed[obj.key] = entity
    t.positions = t.positions or {}
    t.positions[obj.key] = util.pos(entity.position)
    t.surfaces = t.surfaces or {}
    t.surfaces[obj.key] = surface.index
    t.regs = t.regs or {}
    t.regs[obj.key] = script.register_on_object_destroyed(entity)
    util.chart(util.player_force(), surface, entity.position, 24)
    tag_compartment(obj.key, entity)
end

local function place_expedition(surface, obj)
    local name = "bnl-old-expedition"
    if not util.entity_exists(name) then return end
    util.clear(surface, util.area(obj.position, 12))
    local spot = surface.find_non_colliding_position(name, obj.position, 40, 1)
    if not spot then
        -- water (a lake or sea): try further out along the same direction, on land
        obj.tries = (obj.tries or 0) + 1
        if obj.angle and obj.tries <= 20 then
            queue(surface, {kind = "expedition", angle = obj.angle, tries = obj.tries,
                position = util.add(obj.position, util.vector(obj.angle, 64))})
            events.refresh()
        end
        return
    end
    local ship = surface.create_entity({name = name, position = spot, force = "neutral", create_build_effect_smoke = false})
    if not ship then return end
    fill(ship, config.expedition.items)
    local car = config.expedition.car
    if car and util.entity_exists(car.name) then
        local cp = surface.find_non_colliding_position(car.name, util.add(spot, {x = 0, y = 7}), 15, 1)
        local vehicle = cp and surface.create_entity({name = car.name, position = cp, force = "player"})
        if vehicle then vehicle.health = vehicle.max_health * car.health end
    end
    local t = state()
    t.placed.expedition = ship
    t.positions = t.positions or {}
    t.positions.expedition = util.pos(ship.position)
    t.regs = t.regs or {}
    t.regs.expedition = script.register_on_object_destroyed(ship)
    -- the corpse tag appears once the place is charted (or when the recorder is decoded)
    tags.set("expedition", util.player_force(), surface, util.add(spot, {x = 3, y = 5}), "expedition",
        {type = "virtual", name = "signal-info"})
    if t.revealed then util.chart(util.player_force(), surface, spot, 24) end
end

local function place_debris(surface, obj)
    if not util.entity_exists(obj.name) then return end
    local spot = surface.find_non_colliding_position(obj.name, obj.position, 6, 0.5)
    if not spot then return end
    util.clear(surface, util.area(spot, 2))
    local wreck = surface.create_entity({name = obj.name, position = spot, force = "neutral", create_build_effect_smoke = false})
    if wreck and wreck.type == "container" and math.random() < 0.5 then
        local entry = config.falling.cargo[math.random(#config.falling.cargo)]
        if util.item_exists(entry[1]) then util.supply(wreck, entry[1], util.int({entry[2], entry[3]})) end
    end
    if math.random() < 0.4 and util.entity_exists("small-scorchmark-tintable") then
        surface.create_entity({name = "small-scorchmark-tintable", position = spot})
    end
end

place = function(obj)
    local surface = game.get_surface(obj.surface)
    local t = state()
    t.objects[obj.id] = nil
    if not surface then return end
    if obj.kind == "debris" then
        place_debris(surface, obj)
    elseif obj.kind == "compartment" then
        place_compartment(surface, obj)
    elseif obj.kind == "expedition" then
        place_expedition(surface, obj)
    end
end

local function on_chunk_generated(event)
    local t = storage.bnl.trail
    local p = event.position
    local key = p.x .. ":" .. p.y
    local list = t.waiting[key]
    if not list then return end
    local surface = event.surface
    local keep
    for _, id in ipairs(list) do
        local obj = t.objects[id]
        if obj and not obj.placing then
            if obj.surface ~= surface.index then
                keep = keep or {}
                keep[#keep + 1] = id
            elseif ready(surface, obj.position) then
                place_later(obj)
            end
        end
    end
    t.waiting[key] = keep
    if not next(t.waiting) then events.refresh() end
end

local function forget_surface(event)
    local t = storage.bnl and storage.bnl.trail
    if not t then return end
    for id, obj in pairs(t.objects) do
        if obj.surface == event.surface_index then t.objects[id] = nil end
    end
    for key, list in pairs(t.waiting) do
        for i = #list, 1, -1 do
            if not t.objects[list[i]] then table.remove(list, i) end
        end
        if not list[1] then t.waiting[key] = nil end
    end
    events.refresh()
end

events.on(defines.events.on_surface_deleted, forget_surface)
events.on(defines.events.on_surface_cleared, forget_surface)
events.dynamic(defines.events.on_chunk_generated, on_chunk_generated, function()
    local t = storage.bnl and storage.bnl.trail
    return t ~= nil and next(t.waiting) ~= nil
end)

-- The flight recorder names the beacons and points at the previous expedition.
function M.reveal()
    local t = state()
    t.revealed = true
    for key, entity in pairs(t.placed) do
        if entity.valid then
            util.chart(util.player_force(), entity.surface, entity.position, 24)
            if key ~= "expedition" then tag_compartment(key, entity) end
        end
    end
end

-- "pending" (not placed yet or never), "valid" with the entity, or "gone" (taken apart, destroyed).
function M.placed(key)
    local t = storage.bnl and storage.bnl.trail
    local entity = t and t.placed[key]
    if entity == nil then return "pending" end
    if entity.valid then return "valid", entity end
    return "gone"
end

function M.compartment(key)
    local t = storage.bnl and storage.bnl.trail
    local entity = t and t.placed[key]
    return entity and entity.valid and entity or nil
end

return M
