-- The saved order is rebuilt only when prototypes or the setting change.
-- The reverse lookup is local to this Lua state and is rebuilt lazily on load.
local tool_ranks
local function index_tools()
    tool_ranks = nil
    local mode = settings.global["inventory-repair-order"].value
    local low_first = mode == "low-first"
    local qualities, grade = {}, {}
    for name, proto in pairs(prototypes.quality) do
        if name ~= "quality-unknown" and (mode ~= "ignore" or name == "normal") then
            qualities[#qualities+1] = name
            local defect = tonumber(name:match("^ic%-defect%-(%d+)$"))
            grade[name] = defect and -defect or proto.level
        end
    end
    table.sort(qualities, function(a, b)
        if grade[a] == grade[b] then return a < b end
        return grade[a] > grade[b]
    end)
    local tools, infinite, speeds = {}, {}, {}
    for name, proto in pairs(prototypes.get_item_filtered{{filter="type", type="repair-tool"}}) do
        local speed = proto.speed
        if speed and speed > 0 then
            speeds[name] = speed
            local list = proto.infinite and infinite or tools
            list[#list+1] = name
        end
    end
    local order = {}
    local function append(list, slow_first)
        table.sort(list, function(a, b)
            if speeds[a] == speeds[b] then return a < b end
            if slow_first then return speeds[a] < speeds[b] end
            return speeds[a] > speeds[b]
        end)
        for _, name in ipairs(list) do
            for i = 1, #qualities do
                order[#order+1] = {name=name, quality=qualities[slow_first and #qualities-i+1 or i]}
            end
        end
    end
    append(infinite, false)
    append(tools, low_first)
    storage.repair_tools = order
end

local function ranks()
    if tool_ranks then return tool_ranks end
    if not storage.repair_tools then index_tools() end
    tool_ranks = {}
    for rank, tool in ipairs(storage.repair_tools) do
        local by_quality = tool_ranks[tool.name] or {}
        by_quality[tool.quality], tool_ranks[tool.name] = rank, by_quality
    end
    return tool_ranks
end

local function usable(pack)
    if not (pack and pack.valid_for_read) then return false end
    local proto = pack.prototype
    return (proto.speed or 0) > 0 and (proto.infinite or (pack.durability or 0) > 0)
end

local function best_rank(inventory)
    local scores = ranks()
    local best
    -- Keep the common case native: only enumerate individual slots on a miss.
    for _, item in pairs(inventory.get_contents()) do
        local by_quality = scores[item.name]
        local score = by_quality and by_quality[item.quality]
        if score and (not best or score < best) then
            best = score
            if best == 1 then break end
        end
    end
    return best
end

local function find_pack(inventory, best)
    local pack, slot = inventory.find_item_stack(storage.repair_tools[best])
    if usable(pack) then return pack, slot end
    local scores = ranks()
    local selected, selected_slot
    best = math.huge
    for i = 1, #inventory do
        local item = inventory[i]
        local by_quality = item.valid_for_read and scores[item.name]
        local score = by_quality and by_quality[item.quality.name]
        if score and score < best and usable(item) then
            selected, selected_slot, best = item, i, score
            if best == 1 then break end
        end
    end
    return selected, selected_slot
end

local function repair(player, ticks)
    local inventory = player.get_main_inventory()
    if not (inventory and inventory.valid) then return false end
    local best = best_rank(inventory)
    if not best then return false end
    local pack, slot
    for i = 1, #inventory do
        local item = inventory[i]
        local health = i ~= slot and item.valid_for_read and item.health
        if health and health < 1 then
            local entity = item.prototype.place_result
            local multiplier = entity and entity.repair_speed_modifier
            if multiplier and multiplier > 0 then
                -- Do not fetch a pack (or scan for a usable alternative) on
                -- the final pass over an already repaired inventory.
                if not pack then
                    pack, slot = find_pack(inventory, best)
                    if not pack then return false end
                    if i == slot then goto continue end
                end
                local quality, count = item.quality, item.count
                local maximum = entity.get_max_health(quality)
                local tool = pack.prototype
                local speed = tool.speed * multiplier / count
                if maximum > 0 and speed > 0 then
                    local name = item.name
                    local cost = math.min(ticks, math.ceil((1-health) * maximum / speed))
                    if not tool.infinite then
                        cost = math.min(cost, pack.durability)
                        if cost <= 0 then return false end
                        pack.drain_durability(cost)
                    end
                    -- Consuming the final pack must not turn a different stack
                    -- into a repair target if the inventory has moved.
                    if not (item.valid and item.valid_for_read and item.health == health and item.name == name
                        and item.quality == quality and item.count == count) then return false end
                    item.health = math.min(1, health + cost * speed / maximum)
                    if item.health == 1 and player.auto_sort_main_inventory then inventory.sort_and_merge() end
                    player.play_sound{path="inventory-repair-manual", position=player.position}
                    return true
                end
            end
        end
        ::continue::
    end
    return false
end

local function instant_repair(player)
    local inventory = player.get_main_inventory()
    if not inventory then return end
    for i = 1, #inventory do
        local item = inventory[i]
        if item.valid_for_read and item.health < 1 then item.health = 1 end
    end
end

local sync_tick, registered_interval
local function check_all_players(event)
    -- Changing the interval changes the next global multiple, not how much
    -- time has passed since the previous repair pass. Never bank idle time.
    local last = storage.last_repair_pass
    local ticks = registered_interval
    if last and last <= event.tick then ticks = math.min(ticks, event.tick - last) end
    storage.last_repair_pass = event.tick
    if ticks == 0 then return end
    for index, player in pairs(storage.players) do
        if not (player.valid and player.connected) then
            storage.players[index] = nil
        elseif player.cheat_mode or player.controller_type == defines.controllers.editor then
            instant_repair(player)
            storage.players[index] = nil
        elseif not repair(player, ticks) then
            storage.players[index] = nil
        end
    end
    sync_tick()
end

-- During on_load only read the saved work and restore the local subscription.
sync_tick = function()
    local wanted = storage.players and next(storage.players) and settings.global["inventory-repair-interval"].value or nil
    if registered_interval == wanted then return end
    if registered_interval then script.on_nth_tick(registered_interval, nil) end
    registered_interval = wanted
    if wanted then script.on_nth_tick(wanted, check_all_players) end
end

local function initialize()
    index_tools()
    storage.players = {}
    for _, player in pairs(game.connected_players) do storage.players[player.index] = player end
    sync_tick()
end

local events = defines.events
script.on_init(initialize)
script.on_load(sync_tick)
script.on_configuration_changed(initialize)
script.on_event({events.on_player_joined_game, events.on_player_main_inventory_changed,
    events.on_player_controller_changed, events.on_player_respawned, events.on_player_cheat_mode_enabled,
    events.on_player_cheat_mode_disabled}, function(event)
    local player = game.get_player(event.player_index)
    if player and player.connected and not storage.players[player.index] then
        storage.players[player.index] = player
        if not registered_interval then sync_tick() end
    end
end)
script.on_event({events.on_player_left_game, events.on_player_removed}, function(event)
    storage.players[event.player_index] = nil
    sync_tick()
end)
script.on_event(events.on_runtime_mod_setting_changed, function(event)
    if event.setting == "inventory-repair-interval" then sync_tick()
    elseif event.setting == "inventory-repair-order" then initialize() end
end)
