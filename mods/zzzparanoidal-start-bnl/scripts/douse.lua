-- Left click with a barrel or fuel in the cursor (custom input "bnl-douse"). The click handler works
-- all game long (it costs nothing between clicks); the "too hot" guard of opened GUIs exists only
-- during the start fires: while the fire watch runs or anything burns (scripts/fire.lua refreshes
-- the events when both end).
-- * Water barrel: a click anywhere within reach puts out everything within config.fire.water.radius
--   of the spot: every burning start wreck (or the starliner) reaching into it (big steam cloud),
--   every fire entity (grass, trees, fuel pools, flammable fluids, lightning fires of paranoidal-rain)
--   with steam, and through the remote "flammable_oils" the overheating tanks and the ammunition
--   cook-offs of paranoidal-flammable-fluids. During the start fires what was put out stays wet for
--   config.fire.water.calm (scripts/fire.lua): it does not catch fire again, setting it alight only
--   makes white steam; after the start nothing stays wet. One barrel per click; the empty barrel
--   goes back into the inventory.
-- * Empty barrel on a water tile within reach: every empty barrel in the inventory is filled.
-- * Fuel (only during the start fires; a fuel or gas barrel, oxygen, solid fuel and better) thrown on a burning wreck or burning
--   ground: it flares up as config.fire.misuse.fires ordinary ground fires around the spot; each goes
--   out by itself after misuse.seconds and meanwhile burns and lights what is next to it by the usual
--   rules of fire.
-- * Any other left click on a burning wreck: "too hot" (it cannot be opened, only put out).
local config = require("bnl-config")
local util = require("scripts.util")
local events = require("scripts.events")
local fire = require("scripts.fire")
local scheduler = require("scripts.scheduler")
local M = {}
local cfg = config.fire.water
local misuse = config.fire.misuse

local WATER = {}
for _, name in ipairs(cfg.items) do WATER[name] = true end
local EMPTY = "barrel"
local FILLED = "water-barrel"

-- Fuel that must never be thrown into a fire: the hazards of the wrecks (fuel and gas barrels,
-- high-tech fuel, oxygen), every barrel of a fluid that burns and every chemical fuel of at least
-- misuse.min_fuel_value (solid fuel and better, also in canisters). Coal, wood and coke do not count.
local fuel_cache = {}
local listed = {}
for _, kind in ipairs({"barrel", "gas", "fuel", "oxygen"}) do
    local spec = config.fire.hazards[kind]
    for _, entry in ipairs(spec and spec.items or {}) do listed[entry[1]] = true end
end
-- Factorio 2.1: item prototypes list their fuel categories (fuel_categories, nil when empty).
local function is_nuclear_fuel(item)
    for _, category in pairs(item.fuel_categories or {}) do
        if category == "nuclear" then return true end
    end
    return false
end

local function is_fuel(name)
    local known = fuel_cache[name]
    if known ~= nil then return known end
    local item = prototypes.item[name]
    local result = false
    if item and not WATER[name] then
        if listed[name] then
            result = true
        elseif item.fuel_value >= misuse.min_fuel_value and not is_nuclear_fuel(item) then
            result = true
        elseif name:sub(-7) == "-barrel" then
            local fluid = prototypes.fluid[name:sub(1, -8)]
            result = fluid ~= nil and fluid.fuel_value > 0
        end
    end
    fuel_cache[name] = result
    return result
end

local function take_one(player)
    local stack = player.cursor_stack
    local name, quality, health = stack.name, stack.quality.name, stack.health
    if stack.count > 1 then stack.count = stack.count - 1 else stack.clear() end
    return name, quality, health
end

local function give_or_spill(character, inventory, name, count, quality, health)
    local item = {name = name, count = count, quality = quality, health = health}
    item.count = count - inventory.insert(item)
    if item.count > 0 then
        character.surface.spill_item_stack({position = character.position, stack = item,
            enable_looted = true, allow_belts = false, use_start_position_on_failure = true})
    end
end

-- Only an emptied fluid barrel leaves a shell. Keep its quality on the ground as well.
local function drop_empty(player, name, quality, health)
    if name:sub(-7) == "-barrel" and prototypes.item[EMPTY] then
        give_or_spill(player.character, player.character, EMPTY, 1, quality, health)
    end
end

local function burning_here(surface, target, position)
    if target and target.valid and fire.is_burning(target) then return true end
    return surface.count_entities_filtered({type = "fire", position = position, radius = cfg.spill_radius, limit = 1}) > 0
end

-- The fuel hits the fire: a flare-up and ordinary ground fires around that go out by themselves.
local function flare_up(player, surface, position)
    surface.create_entity({name = "big-explosion", position = position})
    local fires = {}
    for _ = 1, util.int(misuse.fires) do
        local p = util.add(position, util.vector(math.random(), util.float(misuse.radius)))
        local flame = fire.make_fire(surface, p, misuse.flames)
        if flame then fires[#fires + 1] = flame end
    end
    for _, flame in ipairs(fires) do
        scheduler.after(util.int({misuse.seconds[1] * 60, misuse.seconds[2] * 60}), "douse-fire-out", {fire = flame})
    end
    player.print({"bnl.fuel-on-fire"}, {color = {r = 1, g = 0.45, b = 0.15}})
end

scheduler.handler("douse-fire-out", function(job)
    local flame = job.fire
    if flame and flame.valid then flame.destroy() end
end)

local function fill_barrels(player)
    local character = player.character
    local inventory = character and character.get_main_inventory()
    if not (inventory and prototypes.item[FILLED]) then return false end
    local cursor = player.cursor_stack
    local count, quality, health = cursor.count, cursor.quality.name, cursor.health
    local keep = math.min(count, prototypes.item[FILLED].stack_size)
    if not cursor.set_stack({name = FILLED, count = keep, quality = quality, health = health}) then return false end
    local batches = {}
    if keep < count then batches[1] = {count = count - keep, quality = quality, health = health} end
    -- Find the actual empty stacks, not just normal quality. Read wear before removing a
    -- stack. Collect before inserting: the main inventory can compact or gain empty slots.
    for _, entry in ipairs(inventory.get_contents()) do
        if entry.name == EMPTY then
            local id = {name = EMPTY, quality = entry.quality}
            local stack = inventory.find_item_stack(id)
            while stack do
                batches[#batches + 1] = {count = stack.count, quality = entry.quality, health = stack.health}
                stack.clear()
                stack = inventory.find_item_stack(id)
            end
        end
    end
    for _, batch in ipairs(batches) do
        give_or_spill(character, inventory, FILLED, batch.count, batch.quality, batch.health)
    end
    player.play_sound({path = "utility/inventory_move"})
    return true
end

local function too_hot(player, target)
    if target and target.valid and fire.is_burning(target) and player.can_reach_entity(target) then
        fire.too_hot(player, target)
    end
end

local function on_click(event)
    local player = game.get_player(event.player_index)
    -- only the body acts: in the remote view (map, camera) the cursor is far from the character
    if not (player and player.character and player.controller_type == defines.controllers.character) then return end
    local character = player.character
    local position = event.cursor_position
    local surface = character.surface
    if surface ~= player.surface then return end
    local stack = player.cursor_stack
    local name = stack and stack.valid_for_read and stack.name or nil
    local target = player.selected
    if not name then
        too_hot(player, target) -- an empty hand would open it
        return
    end
    if name ~= EMPTY and not WATER[name] and not (M.start_fires() and is_fuel(name)) then
        too_hot(player, target)
        return
    end
    local in_reach = util.distance(character.position, position) <= player.reach_distance
    if name == EMPTY then
        if in_reach and surface.get_tile(position.x, position.y).collides_with("water_tile") then
            fill_barrels(player)
        else
            too_hot(player, target)
        end
        return
    end
    if WATER[name] then
        if not in_reach then return end
        drop_empty(player, take_one(player))
        -- Quenching a wreck also wets the ground. Remove ordinary flames
        -- first so a wet spot cannot silently consume their steam effects.
        fire.put_out(surface, position, cfg.radius, true)
        if M.start_fires() then
            if fire.quench_area(surface, position, cfg.radius) > 0 then
                if target and player.opened == target then player.opened = nil end -- the click also opened the wreck
            end
        end
        local oils = remote.interfaces["flammable_oils"]
        if oils and oils.extinguish_area then
            remote.call("flammable_oils", "extinguish_area", surface.index, position, cfg.radius)
        end
        fire.steam(surface, position, 1, 4, "bnl-steam-small")
        return
    end
    if in_reach and burning_here(surface, target, position) then
        drop_empty(player, take_one(player))
        if player.opened == target then player.opened = nil end
        flare_up(player, surface, target and target.valid and target.position or position)
        return
    end
    too_hot(player, target) -- an item in hand would go into it
end

-- The start fires are on: the fire watch runs or something burns (storage only, see events.lua).
M.start_fires = fire.active

events.on("bnl-douse", on_click)
events.dynamic(defines.events.on_gui_opened, fire.on_gui_opened, M.start_fires)

return M
