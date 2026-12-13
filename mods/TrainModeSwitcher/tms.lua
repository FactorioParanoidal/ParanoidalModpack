local M = {}

local function own_train(entity, force)
    if not (entity and entity.valid and entity.force == force) then return end
    local train = entity.train
    if train and train.valid then return train end
end

local function provide_selectiontool(player)
    local cursor = player.cursor_stack
    if not (cursor and cursor.valid) or (cursor.valid_for_read and cursor.name == "tms-switcher") then return end
    if player.clear_cursor() and cursor.valid then
        cursor.set_stack({name = "tms-switcher", count = 1})
    end
end

function M.toggle(event)
    local player = game.get_player(event.player_index)
    if not (player and player.valid) then return end
    local selected = player.selected
    if not selected then return provide_selectiontool(player) end
    local train = own_train(selected, player.force)
    if train then train.manual_mode = not train.manual_mode end
end

local function select_area(event, alt)
    if event.item ~= "tms-switcher" or #event.entities == 0 then return end
    local player = game.get_player(event.player_index)
    if not (player and player.valid) then return end
    local force = player.force
    local set_mode = settings.get_player_settings(player)["tms-alt-mode"].value
    -- A single locomotive cannot duplicate a train within this selection.
    local switched = #event.entities > 1 and {} or nil
    for _, entity in pairs(event.entities) do
        local train = own_train(entity, force)
        if train then
            local id = switched and train.id
            if not switched or not switched[id] then
                if switched then switched[id] = true end
                if set_mode then train.manual_mode = alt
                else train.manual_mode = not train.manual_mode end
            end
        end
    end
end

function M.select(event) select_area(event, false) end
function M.alt_select(event) select_area(event, true) end
function M.shortcut(event)
    if event.prototype_name == "tms-toggle" then M.toggle(event) end
end

return M
