local M = {}

local rolling_stock = {locomotive = true, ["cargo-wagon"] = true, ["fluid-wagon"] = true, ["artillery-wagon"] = true}
local function own_train(entity, force)
    if not (entity and entity.valid and rolling_stock[entity.type] and entity.force == force) then return end
    local train = entity.train
    if train and train.valid then return train end
end

local function may_switch(player, area)
    if not (player and player.valid) or player.controller_type == defines.controllers.spectator then return false end
    local group = player.permission_group
    return not group or (group.allows_action(defines.input_action.set_train_stopped)
        and (not area or group.allows_action(defines.input_action.select_area)))
end

local function provide_selectiontool(player)
    local cursor = player.cursor_stack
    if not (cursor and cursor.valid) or (cursor.valid_for_read and cursor.name == "tms-switcher") then return end
    if not may_switch(player, true) or not player.clear_cursor() or not may_switch(player, true) then return end
    cursor = player.cursor_stack
    if cursor and cursor.valid and not cursor.valid_for_read and not player.cursor_record then
        cursor.set_stack({name = "tms-switcher", count = 1})
    end
end

local function set_manual(train, manual)
    if train.manual_mode == manual then return end
    train.manual_mode = manual
    if not train.valid then return end
    local shortcuts = remote.interfaces["Shortcuts-ick"]
    if shortcuts and shortcuts.refresh_train and #train.passengers > 0 then
        remote.call("Shortcuts-ick", "refresh_train", train)
    end
end

function M.toggle(event)
    local player = game.get_player(event.player_index)
    if not may_switch(player, false) then return end
    local selected = player.selected
    if not selected then return provide_selectiontool(player) end
    local train = own_train(selected, player.force)
    if train then set_manual(train, not train.manual_mode) end
end

local function select_area(event, alt)
    if event.item ~= "tms-switcher" or #event.entities == 0 then return end
    local player = game.get_player(event.player_index)
    if not may_switch(player, true) then return end
    local force = player.force
    local set_mode = settings.get_player_settings(player)["tms-alt-mode"].value
    if #event.entities == 1 then
        local train = own_train(event.entities[1], force)
        if train and event.entities[1].surface == event.surface then
            if set_mode then set_manual(train, alt) else set_manual(train, not train.manual_mode) end
        end
        return
    end
    -- A mode change can rebuild a consist synchronously. Capture the selected
    -- trains before notifying anyone; don't toggle a successor through its tail.
    local seen, selected = {}, {}
    for _, entity in ipairs(event.entities) do
        local train = own_train(entity, force)
        if train and entity.surface == event.surface and not seen[train.id] then
            seen[train.id] = true
            selected[#selected + 1] = {train = train, anchor = entity, manual = train.manual_mode}
        end
    end
    for _, choice in ipairs(selected) do
        if not (may_switch(player, true) and force.valid and player.force == force and event.surface.valid) then return end
        local train = choice.train
        if train.valid and own_train(choice.anchor, force) == train and choice.anchor.surface == event.surface then
            if set_mode then set_manual(train, alt) else set_manual(train, not choice.manual) end
        end
    end
end

function M.select(event) select_area(event, false) end
function M.alt_select(event) select_area(event, true) end
function M.shortcut(event)
    if event.prototype_name == "tms-toggle" then M.toggle(event) end
end

return M
