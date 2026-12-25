NAME = require("shared/constants")

local stop_unused_monitoring = require("scripts/core")
local sync_ghost_monitoring = require("scripts/events")
require("scripts/gui")

---Creates all necessary global tables.
function on_init()
    ---@type table<uint, Playerdata> Table of all `playerdata` tables, indexed by `player_index`
    storage.playerdata = {}

    ---@type uint Last game tick where an event updated mod data
    storage.last_event = 0

    ---@type {min_update_interval: uint} Map settings table
    storage.settings = {min_update_interval=settings.global[NAME.setting.min_update_interval].value --[[@as uint]]}

    ---@type table<string, boolean> Contains registration status of different event handler groups
    storage.events = {inventory=false, logistics=false, nth_tick=false}
end
script.on_init(on_init)

---Re-setups conditional event handlers.
function on_load()
    -- Inventory events are gated by connected users; destruction follows the tracked jobs.
    if storage.events.inventory then
        script.on_event(defines.events.on_player_main_inventory_changed,
            on_player_main_inventory_changed)
        script.on_event(defines.events.on_player_cursor_stack_changed,
            on_player_main_inventory_changed)
    end
    sync_ghost_monitoring()

    -- Logistics event handler
    if storage.events.logistics then
        script.on_event(defines.events.on_entity_logistic_slot_changed,
            on_entity_logistic_slot_changed)
    end

    -- nth_tick event handler
    if storage.events.nth_tick then
        script.on_nth_tick(storage.settings.min_update_interval, on_nth_tick)
    end
end
script.on_load(on_load)

---Validates mod data.
function on_configuration_changed()
    -- Validate `playerdata.job` table and contents
    for _, playerdata in pairs(storage.playerdata) do
        playerdata.job = playerdata.job or {}
        playerdata.job.area = playerdata.job.area or {}
        playerdata.job.ghosts = playerdata.job.ghosts or {}
        playerdata.job.requests = playerdata.job.requests or {}
        playerdata.logistic_requests = playerdata.logistic_requests or {}
        for key, request in pairs(playerdata.job.requests) do
            if not (prototypes.item[request.name] and request.quality and prototypes.quality[request.quality]) then
                playerdata.job.requests[key] = nil
            end
        end
        -- A removed prototype cannot be queried. Drop only the bookkeeping,
        -- never clear a possibly repurposed logistic slot during configuration.
        for key, claim in pairs(playerdata.logistic_requests) do
            if not (claim.name and prototypes.item[claim.name] and claim.quality and prototypes.quality[claim.quality]) then
                playerdata.logistic_requests[key] = nil
            end
        end
        playerdata.job.requests_sorted = sort_requests(playerdata.job.requests)
        playerdata.job.needs_sort = nil
        if playerdata.is_active then
            playerdata.gui = playerdata.gui or {}
            playerdata.options = playerdata.options or {}
            Gui.make_gui(playerdata.index)
        end
        if playerdata.luaplayer.connected and (playerdata.is_active or next(playerdata.logistic_requests) or playerdata.has_updates) then
            register_inventory_monitoring(true)
            register_logistics_monitoring(true)
            register_update(playerdata.index, game.tick)
        end
    end
    sync_ghost_monitoring()
    stop_unused_monitoring()
end
script.on_configuration_changed(on_configuration_changed)

---Re-registers event handlers if appropriate for joining player.
---@param event EventData.on_player_joined_game Event table
function on_player_joined_game(event)
    local playerdata = get_make_playerdata(event.player_index)

    -- The last claim may have disappeared while the owner was offline. The
    -- deferred cleanup must still retire that job and its destruction watches.
    if playerdata.is_active or next(playerdata.logistic_requests) or playerdata.has_updates then
        register_inventory_monitoring(true)
        register_logistics_monitoring(true)
        register_update(playerdata.index, event.tick)
    end
end
script.on_event(defines.events.on_player_joined_game, on_player_joined_game)

---Re-evaluates whether event handlers should continue to be bound.
---@param event EventData.on_player_left_game Event able
function on_player_left_game(event)
    stop_unused_monitoring()
end
script.on_event(defines.events.on_player_left_game, on_player_left_game)

---Deletes playerdata table associated with removed player.
---@param event EventData.on_player_removed Event table
function on_player_removed(event)
    storage.playerdata[event.player_index] = nil
    sync_ghost_monitoring(event.player_index)

    stop_unused_monitoring()
end
script.on_event(defines.events.on_player_removed, on_player_removed)

---Listens to runtime settings changes.
---@param event EventData.on_runtime_mod_setting_changed Event table
function on_runtime_mod_setting_changed(event)
    if event.setting == NAME.setting.min_update_interval then
        local new_value = settings.global[NAME.setting.min_update_interval].value --[[@as uint]]

        -- Reregister on_nth_tick event handler using the new minimum interval
        if storage.events.nth_tick then
            ---@diagnostic disable-next-line
            script.on_nth_tick(nil)
            script.on_nth_tick(new_value, on_nth_tick)
        end

        storage.settings.min_update_interval = new_value
    end
end
script.on_event(defines.events.on_runtime_mod_setting_changed, on_runtime_mod_setting_changed)
