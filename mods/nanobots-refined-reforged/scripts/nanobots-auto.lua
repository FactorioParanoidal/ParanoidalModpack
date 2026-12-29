if not settings.startup["nanobots-auto"].value then return end

local common = require('nanobots-common')
local events = require('scripts/events')

NanobotsAuto = {}

local Queue = require('scripts/hash_queue')
local interface = require('interface')
local paranoidal_debug = require('paranoidal-debug-chat')
local action_notices = require('scripts/action-notices')

local max = math.max

local config = require('config')
require('scripts/armor-mods')
local selected_nano_ammo = common.ammo

--- Failed queue tasks are skipped at most this many times per player and tick; the rest wait
--- for the next tick. A whole queue failing in one tick (the player walked away, ran out of
--- items) used to be one long freeze.
local MAX_TRIES_PER_TICK = 10

-- This bounds Lua visits, not the native result array returned by a search.
local MAX_CANDIDATES_PER_FILL = 250

-- ----local function forward declarations---- --
local nano_network_check
local nano_state
local forget_state
local cooldown
local refill


-- ----Public functions---- --

--- Ticks between two shots of the emitter
--- @param player LuaPlayer
--- @return number
cooldown = function(player)
    return max(1, config.get_auto_speed(player.force.get_gun_speed_modifier('nano-ammo')))
end

--- Refill an empty queue, or run its next task
--- @param player LuaPlayer
--- @param pdata table
--- @param tick uint
local function run_player_queue(player, pdata, tick)
    local queue = pdata.queue
    if (pdata.next_auto_tick or tick) > tick then
        return
    end

    if not (queue and queue.active) then
        -- Finish the current traversal before reporting completion or a supply shortage.
        if pdata.active then
            local unfinished = NanobotsAuto.fill_player_queue(player)
            if pdata.queue and pdata.queue.active then return end
            if unfinished then
                pdata.next_auto_tick = tick + cooldown(player)
            else
                if not settings.get_player_settings(player)["nanobots-mute-launcher"].value then
                    if pdata.lacking_supplies then
                        player.play_sound({path = "nano-sound-error"})
                    else
                        player.play_sound({path = "nano-sound-complete"})
                    end
                end
                pdata.active = false
            end
        end
        return
    end

    --queue has tasks
    pdata.active = true
    pdata.lacking_supplies = false

    if not nano_state(player) then
        -- No emitter with ammo, or a construction network covers the player: every task
        -- would fail its first check, so drop them all at once. The refill on the next tick
        -- plays the sound, as it did when the tasks failed one by one.
        Queue.clear(queue)
        return
    end

    --do actions until one works, the queue runs out or the per-tick budget is spent
    local success, tries = false, 0
    repeat
        success = Queue.execute(queue)
        tries = tries + 1
    until success or not queue.active or tries >= MAX_TRIES_PER_TICK

    if not player.valid or storage.players[player.index] ~= pdata then return end
    if success or not queue.active then
        -- After a success the launcher has to cool down. A queue that ran dry on failures
        -- waits as long before the next scan, instead of rescanning the area every tick.
        pdata.next_auto_tick = tick + cooldown(player)
        if config.DEBUG then
            game.print("next_auto_tick: " .. pdata.next_auto_tick)
        end
    end
end

local function has_work(pdata)
    return pdata and (pdata.active or (pdata.queue and pdata.queue.active))
end

NanobotsAuto.has_work = function(player)
    return has_work(storage.players[player.index])
end

NanobotsAuto.process_player = function(player, tick)
    local pdata = storage.players[player.index]
    if not has_work(pdata) then return false end
    if not player.character then return false end
    run_player_queue(player, pdata, tick)
    return player.valid and storage.players[player.index] == pdata and has_work(pdata)
end

interface.queue_resets.nano_queue = function()
    for _, pdata in pairs(storage.players) do
        if pdata.queue then Queue.clear(pdata.queue) end
        pdata.active, pdata.lacking_supplies, pdata.next_auto_tick, pdata.nano_scan = nil, nil, nil, nil
    end
end

interface.queue_counts.nano_queue = function()
    local jobs, keys = 0, 0
    for _, pdata in pairs(storage.players) do
        if pdata.queue then
            local n, k = Queue.count(pdata.queue)
            jobs, keys = jobs + n, keys + k
        end
    end
    return jobs, keys
end

--- @param player LuaPlayer
--- @return boolean unfinished the scan stopped at its budget; the rest of the area is for the next refill
NanobotsAuto.fill_player_queue = function(player)
    local pdata = storage.players[player.index]
    local queue = pdata and pdata.queue
    if not pdata or queue and Queue.length(queue) >= config.MAX_QUEUE_SIZE then
        -- nothing could be added, so don't scan
        return false
    end
    local state = nano_state(player)
    if not state then
        pdata.nano_scan = nil
        return false
    end
    -- A cooldown expiry and the roster poll can coincide. Charge only one
    -- scan budget per tick to this player.
    if pdata.nano_fill_tick == game.tick then return pdata.nano_scan ~= nil end
    pdata.nano_fill_tick = game.tick
    return refill(player, pdata, state)
end

-- ----Local functions---- --

--- The player-level checks every queued task used to repeat: a character, no construction
--- network around it, the emitter selected with ammo, and the ammo radius. Worked out once per
--- player and tick; the network check alone is a network search, and it gave the same answer for
--- every target (it is made at the character's position).
--- @class NanoState
--- @field character LuaEntity
--- @field position MapPosition the character's
--- @field surface_index uint the character's
--- @field ammo LuaItemStack
--- @field ammo_name string
--- @field radius number

local state_tick = -1
---@type table<uint, NanoState|false>
local states = {}

--- @param player LuaPlayer
--- @return NanoState?
nano_state = function(player)
    local tick = game.tick
    if tick ~= state_tick then
        state_tick = tick
        states = {}
    end
    local state = states[player.index]
    if state == nil then
        state = false
        local character = player.character
        local ammo, ammo_name = selected_nano_ammo(character)
        if ammo then
            local position = character.position
            if player.force.get_gun_speed_modifier('nano-ammo') > -1 and nano_network_check(character, position) then
                state = {
                    character = character,
                    position = position,
                    surface_index = character.surface_index,
                    force_index = player.force_index,
                    ammo = ammo,
                    ammo_name = ammo_name,
                    radius = get_ammo_radius(player, ammo),
                }
            end
        end
        states[player.index] = state
    end
    return state or nil
end

--- After an action spent ammo the cached state may be stale
--- @param player LuaPlayer
forget_state = function(player)
    states[player.index] = nil
end

--- The player's state, if they are using this kind of nanobot ammo
--- @param player LuaPlayer?
--- @param target_ammo_name string "constructors" or "levelers"
--- @return NanoState?
local function player_using_ammo(player, target_ammo_name)
    local state = player and nano_state(player)
    if state and state.ammo_name == 'ammo-nano-' .. target_ammo_name then
        return state
    end
    return nil
end

local function has_powered_equipment(character, eq_name)
    local grid = character.grid
    if not grid then return false end
    -- find(string) only matches normal quality and returns the first chip.
    for _, eq in ipairs(grid.equipment) do
        if eq.name == eq_name and eq.energy > 0 then return true end
    end
    return false
end

local function reset_player(event)
    states[event.player_index] = nil
    local pdata = storage.players[event.player_index]
    if not pdata then return end
    if pdata.queue then Queue.clear(pdata.queue) end
    pdata.nano_scan, pdata.active, pdata.lacking_supplies, pdata.nano_fill_tick = nil, nil, nil, nil
end

events.on({defines.events.on_player_died, defines.events.on_player_changed_force, defines.events.on_player_respawned}, reset_player)

--- Is the player character not in a logistic network or has a working nano-interface
--- @param character LuaEntity
--- @return boolean
nano_network_check = function(character, position)
    if has_powered_equipment(character, 'equipment-bot-chip-nanointerface') then
        return true
    else
        local c = character
        local cell = c.logistic_cell
        local network = cell and cell.logistic_network
        if network and cell.construction_radius > 0 and network.all_construction_robots > 0 then
            return false
        end
        local personal = cell and cell.mobile and network
        for _, nearby in pairs(c.surface.find_logistic_networks_by_construction_area(position, c.force)) do
            if nearby ~= personal and nearby.all_construction_robots > 0 then return false end
        end
        return true
    end
end

--- Is the target within the ammo radius of the character? The character, not the player: in
--- remote view the player's position and surface are the camera's.
--- @param target LuaEntity|LuaTile
--- @param state NanoState
--- @return boolean
local function within_radius(position, state)
    local dx, dy = position.x - state.position.x, position.y - state.position.y
    return dx * dx + dy * dy <= state.radius * state.radius
end

--- within_radius, and on the character's surface (a queued target may be on the surface the
--- player left)
--- @param target LuaEntity|LuaTile
--- @param state NanoState
--- @return boolean
local function in_reach(target, state)
    return target.surface.index == state.surface_index and within_radius(target.position, state)
end

--[[Nano Emitter Queue Handler --]]
-- Queued items are handled one at a time,
-- check validity of all stored objects at this point, They could have become
-- invalidated between the time they were entered into the queue and now.

--- @param data Nanobots.data
--- @param ammo_kind string "constructors" or "levelers"
--- @param target_finder function
--- @return boolean success
local function run_task(data, ammo_kind, target_finder)
    local entity = data.entity
    local player = game.get_player(data.player_index)

    --perform ALL the checks again
    local state = player_using_ammo(player, ammo_kind)
    if not state or not entity.valid or not in_reach(entity, state) or state.character ~= player.character
        or (data.actor and data.actor ~= state.character) or (data.force_index and data.force_index ~= player.force_index)
        or state.force_index ~= player.force_index then return false end

    local target_type = target_finder(entity, player)
    if target_type ~= data.target_type then
        return false
    end

    if config.DEBUG then
        game.print("Извлечено из очереди " .. target_type .. " действие")
    end

    if not is_valid_nanobot_target(entity, target_type, player) then
        --target is not valid for some reason, e.g., non-minable or already being repaired
        return false
    end

    if not has_supplies_for_nanobot_action(entity, target_type, player) then
        --player doesn't have the supplies necessary
        return false
    end

    forget_state(player)
    if perform_nanobot_action(entity, target_type, player) then
        ammo_drain(player, state.ammo, 1, state.ammo_name)
        if config.DEBUG then
            game.print("Действие выполнено: " .. target_type)
        end
        return true
    end
    paranoidal_debug.print("Ошибка Nanobots: действие не выполнено, тип: " .. target_type, player)
    if not paranoidal_debug.enabled() then
        action_notices.failed(player, target_type, entity)
    end
    return false
end

--- @param data Nanobots.data
function Queue.constructor(data)
    if not run_task(data, "constructors", NanobotsCommon.get_constructor_target_type) then
        return false
    end
    local target_type = data.target_type
    if target_type == "empty" or target_type == "clear_ground" or target_type == "insert_request"
                              or target_type == "removal_request" then
        --these actions repeatedly target the same entity, so should be re-queued to save us polling
        --the region over and over
        local entity, player = data.entity, game.get_player(data.player_index)
        local pdata = player and storage.players[player.index]
        if pdata and pdata.queue and player.character == data.actor and data.force_index == player.force_index and entity.valid then
            data.target_type = common.get_constructor_target_type(entity, player)
            if data.target_type and Queue.length(pdata.queue) < config.MAX_QUEUE_SIZE then Queue.insert(pdata.queue, data) end
        end
    end
    return true
end

--- @param data Nanobots.data
function Queue.leveler(data)
    return run_task(data, "levelers", NanobotsCommon.get_leveler_target_type)
end

--- Search the area around the character with the given filter
--- @param state NanoState
--- @param filter EntitySearchFilters
--- @return LuaEntity[]
local function search(state, filter)
    filter.position = state.position
    filter.radius = state.radius
    return state.character.surface.find_entities_filtered(filter)
end

local function group_results(state, force, constructors, tiles, group)
    if constructors then
        if group == 1 then return search(state, {to_be_deconstructed = true}) end
        if group == 2 then return search(state, {to_be_upgraded = true, force = force}) end
        if group == 3 then
            return search(state, {type = tiles and {'entity-ghost', 'tile-ghost'} or 'entity-ghost', force = force})
        end
        if group == 4 then return search(state, {name = 'item-request-proxy', force = force}) end
        -- No native damage filter; charge every visited result to the Lua budget.
        return search(state, {force = force})
    end
    if group == 1 then return search(state, {type = {'tree', 'cliff'}, force = 'neutral'}) end
    if group == 2 then return search(state, {type = 'simple-entity'}) end
    return state.character.surface.find_tiles_filtered{position = state.position, radius = state.radius, collision_mask = 'water_tile'}
end

--- Key under which a supply check can be shared by targets of one fill: the items to place
--- depend only on the ghost's prototype and quality, and the inventory does not change meanwhile.
local SHARED_SUPPLY_ACTIONS = { build = true, build_tile = true, upgrade_tile = true }

refill = function(player, pdata, state)
    local constructors = state.ammo_name == 'ammo-nano-constructors'
    local options = settings.get_player_settings(player)
    local tiles = options[constructors and 'nanobots-nano-build-tiles' or 'nanobots-levelers-place-landfill'].value
    local cliffs = not constructors and options['nanobots-levelers-only-targeted-cliffs'].value
    local marked_nature = not constructors and options['nanobots-levelers-destroy-targeted-nature'].value
    local force = player.force
    local scan = pdata.nano_scan
    if not scan or scan.actor ~= state.character or scan.surface ~= state.surface_index or scan.force ~= force.index or scan.ammo ~= state.ammo_name
        or scan.radius ~= state.radius or scan.tiles ~= tiles or scan.cliffs ~= cliffs or scan.marked_nature ~= marked_nature
        or not within_radius(scan.origin, state) then
        scan = {actor = state.character, surface = state.surface_index, force = force.index, ammo = state.ammo_name, origin = state.position,
            radius = state.radius, tiles = tiles, cliffs = cliffs, marked_nature = marked_nature, group = 1, cursor = 1}
    end
    local queue = pdata.queue
    if queue then Queue.prepare(queue) end
    local target_finder = constructors and NanobotsCommon.get_constructor_target_type or NanobotsCommon.get_leveler_target_type
    local ammo_type = constructors and 'constructor' or 'leveler'
    local supplies = {}
    local index = player.index

    --- Queue one target if it qualifies; cheapest checks first: already queued, then in reach,
    --- then what it is and what it needs. The search ran on the character's surface, so only the
    --- distance needs checking here.
    local function consider(target, repair_group)
        if not target.valid then return end
        if repair_group then
            local ratio = target.get_health_ratio()
            if not ratio or ratio >= 1 then return end
        end
        local position = target.position
        if not within_radius(position, state) then return end
        local key_at = Queue.key(target, position)
        if queue and queue._hash[key_at] then return end
        local target_type = target_finder(target, player, repair_group)
        if target_type == nil then
            return
        end

        local key = SHARED_SUPPLY_ACTIONS[target_type] and target_type .. "|" .. target.ghost_name .. "|" .. target.quality.name
        if key and supplies[key] == false and pdata.lacking_supplies then
            -- Known to lack supplies and already reported: the checks below could only end the same
            -- way. Saves the placement test for every ghost of a blueprint the player can't afford.
            return
        end

        if not is_valid_nanobot_target(target, target_type, player) then
            --target is not valid for some reason, e.g., non-minable or already being repaired
            return
        end

        local has_supplies
        if key then
            has_supplies = supplies[key]
            if has_supplies == nil then
                has_supplies = has_supplies_for_nanobot_action(target, target_type, player)
                supplies[key] = has_supplies
            end
        else
            has_supplies = has_supplies_for_nanobot_action(target, target_type, player)
        end
        if not has_supplies then
            --player doesn't have the supplies necessary
            pdata.lacking_supplies = true
            return
        end

        if not queue then
            queue = Queue()
            pdata.queue = queue
        end
        --- @class Nanobots.data
        Queue.insert(queue, {player_index=index, actor=state.character, force_index=force.index,
            entity=target, target_type=target_type, action=ammo_type}, key_at)
    end

    local left = MAX_CANDIDATES_PER_FILL
    local last_group = constructors and 5 or (tiles and 3 or 2)
    -- Refetch the current group rather than retaining a world snapshot. A shifted order may
    -- postpone targets until the next cycle. Small steps don't restart a dense early group;
    -- a move out of the scan origin's reach starts a fresh traversal.
    while scan.group <= last_group do
        if left == 0 or (queue and Queue.length(queue) >= config.MAX_QUEUE_SIZE) then
            pdata.nano_scan = scan
            return true
        end
        local targets = group_results(state, force, constructors, tiles, scan.group)
        local repair_group = constructors and scan.group == 5
        while scan.cursor <= #targets do
            if left == 0 or (queue and Queue.length(queue) >= config.MAX_QUEUE_SIZE) then
                pdata.nano_scan = scan
                return true
            end
            local target = targets[scan.cursor]
            scan.cursor = scan.cursor + 1
            left = left - 1
            consider(target, repair_group)
        end
        scan.group, scan.cursor = scan.group + 1, 1
    end
    pdata.nano_scan = nil
    return false
end
