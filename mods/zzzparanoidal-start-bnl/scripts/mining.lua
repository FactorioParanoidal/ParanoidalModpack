-- Mining of wrecks and the ship: pickaxe targets for containers / simple-entity-with-owner,
-- scripted loot with the start level and quality for start wrecks, repaired stack health.
local config = require("shipwreck-config")
local quality = require("scripts.quality")
local fire = require("scripts.fire")
local tooltip = require("scripts.wreck-tooltip")
local cargo = require("scripts.cargo")
local M = {}

local loot = {[config.ship] = config.ship_loot} -- wreck name -> loot entries
for name, spec in pairs(config.wrecks) do loot[name] = spec.loot end

local targets = {} -- wreck name -> target name
local wreck_of = {} -- target name -> wreck name
for name in pairs(loot) do
    local target = config.target_prefix .. name
    if prototypes.entity[name] and prototypes.entity[target] then
        targets[name] = target
        wreck_of[target] = name
    end
end

function M.filters()
    local filters = {}
    for name in pairs(loot) do
        if prototypes.entity[name] then filters[#filters + 1] = {filter = "name", name = name} end
    end
    for target in pairs(wreck_of) do filters[#filters + 1] = {filter = "name", name = target} end
    return filters
end

local function mining(player, target)
    return player.character and player.selected == target and player.mining_state.mining
end

function M.on_tick(state)
    local entries = state.targets
    local players = next(entries) and game.connected_players
    for id, entry in pairs(entries) do
        local active = false
        if entry.wreck.valid and entry.target.valid and entry.wreck.minable
            and entry.wreck.surface == entry.target.surface
            and entry.wreck.position.x == entry.target.position.x and entry.wreck.position.y == entry.target.position.y then
            for _, player in pairs(players) do
                if mining(player, entry.target) then active = true; break end
            end
        end
        if not active then
            entries[id] = nil
            if entry.target.valid then
                for _, player in pairs(players) do
                    if player.selected == entry.target then
                        player.selected = entry.wreck.valid and entry.wreck.surface == player.surface and entry.wreck or nil
                    end
                end
                entry.target.destroy()
            end
        end
    end

    local watch = state.watch or {}
    for index in pairs(watch) do
        local player = game.get_player(index)
        local wreck = player and player.connected and player.selected
        local target_name = wreck and wreck.valid and targets[wreck.name]
        if not (target_name or (wreck and wreck.valid and wreck_of[wreck.name])) then
            watch[index] = nil -- points elsewhere now
        end
        if target_name and wreck.type == "container" then watch[index] = tooltip.refresh(wreck, nil, watch[index]) end
        local trying = target_name and mining(player, wreck)
        if trying and fire.is_burning(wreck) then
            -- first put it out, then mine it (scripts/fire.lua locks a burning wreck)
            if player.can_reach_entity(wreck) then fire.too_hot(player, wreck) end
        elseif trying and wreck.minable and player.can_reach_entity(wreck) then
            local entry = entries[wreck.unit_number]
            if not entry then
                local target = wreck.surface.create_entity({name = target_name, position = wreck.position,
                    force = wreck.force, snap_to_grid = false})
                if target then
                    target.destructible = false
                    target.health = target.max_health * wreck.get_health_ratio()
                    entry = {wreck = wreck, target = target}
                    entries[wreck.unit_number] = entry
                end
            end
            if entry then player.selected = entry.target end
        end
    end
end

-- Selection changed: a player pointing at a wreck (or its pickaxe target) is watched by on_tick.
-- Returns true when the watch list may have changed.
function M.on_selected(state, event)
    local player = game.get_player(event.player_index)
    local selected = player and player.selected
    if selected and selected.valid and (targets[selected.name] or wreck_of[selected.name]) then
        state.watch = state.watch or {}
        local new = state.watch[event.player_index] == nil
        local hint = true
        if selected.type == "container" then hint = tooltip.refresh(selected) end
        state.watch[event.player_index] = hint
        return new
    elseif state.watch and state.watch[event.player_index] ~= nil then
        state.watch[event.player_index] = nil
        return true
    end
    return false
end

local function is_start(state, entity)
    return state.start[script.register_on_object_destroyed(entity)] == true
end

M.recover_cargo = cargo.recover

-- Contents go to the player before the mining result, so the result buffer holds only loot.
function M.on_pre_player_mined(state, event)
    local entity = event.entity
    if not (entity and entity.valid and entity.type == "container" and loot[entity.name]) then return end
    if not is_start(state, entity) then return end
    local player = game.get_player(event.player_index)
    local inventory = entity.get_inventory(defines.inventory.chest)
    if not (player and inventory) then return end
    M.recover_cargo(state)
    if inventory.is_empty() then return end
    local surface = entity.surface
    local position = player.physical_surface == surface and player.physical_position or entity.position
    local main = player.character and player.character.get_main_inventory()
    for i = 1, #inventory do
        local stack = inventory[i]
        if stack.valid_for_read then
            -- Let the engine split spent magazines and tools exactly once.
            if main and (stack.is_ammo or stack.is_tool or stack.is_repair_tool or stack.item) then
                main.transfer_from_stack(stack)
            else
                local inserted = player.insert(stack)
                if inserted >= stack.count then stack.clear() else stack.count = stack.count - inserted end
            end
            if stack.valid_for_read then cargo.unload(state, surface, position, stack) end
        end
    end
end

-- Only replace this wreck's prototype drops. The event buffer is dynamic
-- and may already contain unrelated contributions from earlier handlers.
local prototype_drops = {}
for name, entries in pairs(loot) do
    local products = {}
    for _, entry in ipairs(entries) do products[entry[1]] = true end
    prototype_drops[name] = products
end

local function scripted_loot(state, buffer, entity, steps)
    local entries, products = loot[entity.name], prototype_drops[entity.name]
    for i = #buffer, 1, -1 do
        local stack = buffer[i]
        if stack.valid_for_read and products[stack.name] and not stack.item then stack.clear() end
    end
    for _, entry in ipairs(entries) do
        local count = quality.roll(entry)
        if count > 0 and prototypes.item[entry[1]] then
            local stack = fire.degrade_loot({name = entry[1], count = count, quality = quality.of(state, entry[1])}, steps)
            if stack then buffer.insert(stack) end
        end
    end
end

local function repair(buffer)
    -- Crash damage must not make recovered items unstackable with ordinary items.
    for i = 1, #buffer do
        local stack = buffer[i]
        if stack.valid_for_read and stack.health < 1 then stack.health = 1 end
    end
end

function M.on_mined(state, event)
    local entity = event.entity
    if not (entity and entity.valid) then return end
    local wreck_name = wreck_of[entity.name]
    if wreck_name then
        for id, entry in pairs(state.targets) do
            if entry.target == entity then
                state.targets[id] = nil
                local player = event.player_index and game.get_player(event.player_index)
                if entry.wreck.valid and player then
                    -- Finish through normal player mining so contents, loot and other mods'
                    -- mining handlers are processed by the engine exactly once.
                    local wreck = entry.wreck
                    if wreck.surface == entity.surface and wreck.position.x == entity.position.x and wreck.position.y == entity.position.y
                        and wreck.minable and not fire.is_burning(wreck) and player.can_reach_entity(wreck)
                        and not player.mine_entity(wreck, true) and wreck.valid and player.valid and player.can_reach_entity(wreck) then
                        player.selected = wreck
                    end
                end
                return
            end
        end
        return
    end
    local buffer = event.buffer
    if not (loot[entity.name] and buffer and buffer.valid) then return end
    if is_start(state, entity) then
        scripted_loot(state, buffer, entity, fire.steps_of(entity))
        -- hazardous cargo of a wreck without an inventory that did not go off in a fire
        local leftover = fire.leftover(entity)
        if leftover then buffer.insert(leftover) end
    else
        repair(buffer)
    end
end

function M.on_destroyed(state, event)
    state.start[event.registration_number] = nil
end

return M
