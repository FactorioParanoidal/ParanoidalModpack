local Requests = require("scripts.requests")

-- Derived from the saved job maps, not saved separately. Counts allow overlapping selections.
local watched, watched_jobs = {}, {}
local sync_ghost_monitoring, on_ghost_destroyed

---Handles the lua shortcut button or hotkey being triggered.
---@param event EventData.on_lua_shortcut|EventData.CustomInputEvent Event table
function on_lua_shortcut(event)
    -- Exclude irrelevant lua shortcuts
    if event.prototype_name and event.prototype_name ~= NAME.shortcut.button then return end

    local player = game.get_player(event.player_index) --[[@as LuaPlayer]]
    local cursor_stack = player.cursor_stack

    -- Abort if player has no cursor stack as they are presumably a spectator
    if not cursor_stack then return end

    if player.is_cursor_blueprint() then
        on_player_selected_blueprint(event)
    else
        local clear_cursor = player.clear_cursor()
        if clear_cursor then
            cursor_stack.set_stack({name=NAME.tool.ghost_counter})
        end
    end
end
script.on_event(defines.events.on_lua_shortcut, on_lua_shortcut)
script.on_event(NAME.input.ghost_counter_selection, on_lua_shortcut)

---Event handler for selection using GC tool
---@param event EventData.on_player_selected_area Event table
---@param ignore_tiles boolean Determines whether tiles are included in count
function on_player_selected_area(event, ignore_tiles)
    if event.item ~= NAME.tool.ghost_counter then return end

    local ghosts, requests = get_selection_counts(event.entities, ignore_tiles)

    -- Open window only if there are non-zero ghost entities
    if next(requests) ~= nil then
        local player_index = event.player_index
        local playerdata = get_make_playerdata(player_index)

        playerdata.job.area = event.area
        playerdata.job.ghosts = ghosts
        playerdata.job.requests = requests
        playerdata.job.requests_sorted = sort_requests(requests)
        sync_ghost_monitoring(player_index)

        update_inventory_info(player_index)
        update_one_time_logistic_requests(player_index)

        Gui.toggle(player_index, true)

        playerdata.luaplayer.clear_cursor()
    end
end
script.on_event(defines.events.on_player_selected_area,
    ---@param event EventData.on_player_selected_area
    function(event) on_player_selected_area(event, true) end)
    script.on_event(defines.events.on_player_alt_selected_area,
    ---@param event EventData.on_player_selected_area
    function(event) on_player_selected_area(event, false) end)

---Handles Ghost counter being activated with a blueprint in cursor.
---@param event EventData.on_lua_shortcut|EventData.CustomInputEvent Event table
function on_player_selected_blueprint(event)
    local player_index = event.player_index
    local playerdata = get_make_playerdata(player_index)
    -- local entities = playerdata.luaplayer.get_blueprint_entities() or {}
    local entities

    local tiles = {}
    if (playerdata.luaplayer.is_cursor_blueprint() and
        playerdata.luaplayer.cursor_stack.valid_for_read) then
        entities = playerdata.luaplayer.cursor_stack.get_blueprint_entities()
        tiles = get_blueprint_tiles(playerdata.luaplayer.cursor_stack)
    end

    -- Abort if player not holding blueprint or empty blueprint
    if not (entities and #entities > 0) and not (tiles and #tiles > 0) then return end

    local requests = get_blueprint_counts(entities, tiles)

    playerdata.job = {
        area={},
        ghosts={},
        requests=requests,
        requests_sorted=sort_requests(requests)
    }
    sync_ghost_monitoring(player_index)

    update_inventory_info(player_index)
    update_one_time_logistic_requests(player_index)

    Gui.toggle(player_index, true)
end

---Updates playerdata.job.requests table as well as one-time requests to see if any can be
---considered fulfilled
---@param event EventData.on_player_main_inventory_changed Event table
function on_player_main_inventory_changed(event)
    local playerdata = get_make_playerdata(event.player_index)
    if not playerdata.is_active and not next(playerdata.logistic_requests) then return end
    if playerdata.luaplayer.controller_type ~= defines.controllers.character then return end

    register_update(playerdata.index, event.tick)
end

---Updates one-time logistic requests table as well as `job.requests`
---@param event EventData.on_entity_logistic_slot_changed Event table
function on_entity_logistic_slot_changed(event)
    -- Exit if event does not involve a player character
    if event.entity.type ~= "character" then return end

    local player = event.entity.player or event.entity.associated_player
    if not player then return end

    local playerdata = storage.playerdata[player.index]
    if not playerdata or not (playerdata.is_active or next(playerdata.logistic_requests)) then return end
    if Requests.slot_changed(playerdata, event) then register_update(player.index, event.tick) end
end

---Triggers an update if the player respawns.
---@param event EventData.on_player_respawned Event data
function on_player_respawned(event)
    local playerdata = get_make_playerdata(event.player_index)
    if not playerdata.is_active and not next(playerdata.logistic_requests) then return end
    register_update(playerdata.index, event.tick)
end
script.on_event(defines.events.on_player_respawned, on_player_respawned)

---Triggers an update if the player dies.
---@param event EventData.on_player_died Event data
function on_player_died(event)
    local playerdata = get_make_playerdata(event.player_index)
    if not playerdata.is_active then return end
    register_update(playerdata.index, event.tick)
end
script.on_event(defines.events.on_player_died, on_player_died)

local function subtract_items(job, items)
    for _, item in pairs(items) do
        local request = job.requests[item.name .. "+" .. item.quality]
        if request then request.count = math.max(0, request.count - item.count) end
    end
end

local function on_upgrade_order_changed(event)
    local entity = event.entity
    if not entity.valid or not entity.unit_number or entity.type == "entity-ghost" or
        entity.type == "tile-ghost" or entity.type == "item-request-proxy" then return end
    local unit = entity.unit_number
    if not watched[unit] then return end
    for player_index, playerdata in pairs(storage.playerdata) do
        local job = playerdata.job
        if (playerdata.is_active or next(playerdata.logistic_requests)) and job.ghosts[unit] then
            subtract_items(job, job.ghosts[unit])
            local items = {}
            if event.name == defines.events.on_marked_for_upgrade then
                local prototype, quality = event.target, event.quality
                if prototype and quality then
                    local item = prototype.items_to_place_this and prototype.items_to_place_this[1]
                    if item then
                        local key = item.name .. "+" .. quality.name
                        local request = job.requests[key] or make_empty_request(item.name, quality.name)
                        request.count = request.count + item.count
                        job.requests[key] = request
                        items[1] = {name=item.name, quality=quality.name, count=item.count}
                    end
                end
            end
            job.ghosts[unit] = items -- remember the selected entity if it is marked again
            job.requests_sorted = sort_requests(job.requests)
            register_update(player_index, event.tick)
        end
    end
end
script.on_event({defines.events.on_cancelled_upgrade, defines.events.on_marked_for_upgrade}, on_upgrade_order_changed)

-- A selected entity can disappear while all its trackers are disconnected.
-- Restore the listener from stored jobs on load, without registering it on an idle map.
local monitoring_ghosts = false
local function sync_listener()
    local needed = next(watched) ~= nil
    if needed ~= monitoring_ghosts then
        script.on_event(defines.events.on_object_destroyed, needed and on_ghost_destroyed or nil)
        monitoring_ghosts = needed
    end
end

local function update_job(player_index, playerdata)
    local old = watched_jobs[player_index]
    local job = playerdata and playerdata.job
    local current = job and job.ghosts
    if old == current then return end
    if old then
        for unit in pairs(old) do
            local count = watched[unit]
            watched[unit] = count > 1 and count - 1 or nil
        end
    end
    watched_jobs[player_index] = current
    if current then
        for unit in pairs(current) do watched[unit] = (watched[unit] or 0) + 1 end
    end
end

sync_ghost_monitoring = function(player_index)
    if player_index then
        update_job(player_index, storage.playerdata[player_index])
    else
        watched, watched_jobs = {}, {}
        for index, playerdata in pairs(storage.playerdata or {}) do update_job(index, playerdata) end
    end
    sync_listener()
end

---Handles `on_object_destroyed` by looking up `event.useful_id` in ghost tables and updates
---requests tables where appropriate
---@param event EventData.on_object_destroyed Event table
on_ghost_destroyed = function(event)
    if event.type ~= defines.target_type.entity or event.useful_id == 0 then return end

    local unit = event.useful_id
    if not watched[unit] then return end
    watched[unit] = nil
    -- Keep handling shared selections in the previous player order.
    for player_index, playerdata in pairs(storage.playerdata) do
        local job = playerdata.job
        local items = job.ghosts[unit]
        if items then
            subtract_items(job, items)
            job.ghosts[unit] = nil
            -- Reconnecting players will refresh their inventory/requests on join.
            if playerdata.luaplayer.connected then register_update(player_index, event.tick) end
        end
    end
    sync_listener()
end

---Handles `on_nth_tick`—processes data for players who have had data updates. Aborts and
---unregisters itself if there were no data updates for any player since the previous function call
---@param event table Event table
function on_nth_tick(event)
    -- Sections can disappear without a slot notification, so poll only active claims at low frequency.
    local poll = event.tick >= (storage.next_request_poll or 0)
    if poll then storage.next_request_poll = event.tick + 60 end
    local pending = false
    for player_index, playerdata in pairs(storage.playerdata) do
        if playerdata.luaplayer.connected then
            if playerdata.has_updates or (poll and next(playerdata.logistic_requests)) then
                playerdata.has_updates = false
                update_inventory_info(player_index)
                update_one_time_logistic_requests(player_index)
                if playerdata.is_active then
                    Gui.update_list(player_index)
                elseif not next(playerdata.logistic_requests) then
                    playerdata.job = {area={}, ghosts={}, requests={}, requests_sorted={}}
                    sync_ghost_monitoring(player_index)
                end
            end
            if next(playerdata.logistic_requests) or playerdata.has_updates then pending = true end
        end
    end

    if not pending and event.tick - storage.last_event > storage.settings.min_update_interval then
        register_nth_tick_handler(false)
    end
    if not is_inventory_monitoring_needed() then register_inventory_monitoring(false) end
    if not is_logistics_monitoring_needed() then register_logistics_monitoring(false) end
end

return sync_ghost_monitoring
