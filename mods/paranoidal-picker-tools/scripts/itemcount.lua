-- Item Count, based on yemtositemcount by Yemto. Counts use the main
-- inventory only, plus the held stack for an ordinary item.
local events = require('utils/events')
local GUI_NAME = 'total_item_count'
local SUFFIXES = {'', 'k', 'M', 'B', 'T', 'Qa', 'Qi', 'Sx', 'Sp', 'Oc', 'No'}
local SEPARATORS = {['1,247'] = ',', ['1.247'] = '.', ['1 247'] = ' '}
local DISABLED = 'yemtositemcount-disable-mod'
local PLANNERS = 'yemtositemcount-disable-blueprint-items'
local REMOTE = 'yemtositemcount-disable-artillery-remote'
local FORMAT = 'yemtositemcount-number-format'

local function display(player, value)
    local center = player.gui.center
    local label = center[GUI_NAME]
    if not value then
        if label then label.destroy() end
        return
    end
    local caption = value .. ' '
    if not label then
        label = center.add {type = 'label', name = GUI_NAME, caption = caption, ignored_by_interaction = true}
        label.style.font = 'default-bold'
    elseif label.caption ~= caption then
        label.caption = caption
    end
end

local function format_number(options, number)
    local mode = options[FORMAT].value
    local separator = SEPARATORS[mode]
    if separator then
        local text = tostring(number):reverse():gsub('(%d%d%d)', '%1' .. separator):reverse():gsub('^[^0-9]+', '')
        return text
    end
    if mode ~= '1,2k' and mode ~= '1.2k' then return tostring(number) end
    local index = 1
    while number >= 1000 and index < #SUFFIXES do
        number = number / 1000
        index = index + 1
    end
    local text = tostring(math.floor(number * 10) / 10)
    if mode == '1,2k' then text = text:gsub('%.', ',') end
    return text .. SUFFIXES[index]
end

local function blueprint_record(player)
    local record = player.cursor_record
    while record and record.valid and record.type == 'blueprint-book' do
        record = record.get_selected_record(player)
    end
    if record and record.valid and record.type == 'blueprint' then return record end
end

local function active_stack(player)
    local stack = player.cursor_stack
    while stack and stack.valid_for_read do
        if not stack.is_blueprint_book then return stack end
        local index = stack.active_index
        if not index then return end
        local book = stack.get_inventory(defines.inventory.item_main)
        if not book or index < 1 or index > #book then return end
        stack = book[index]
    end
end

local function copies(player, options, blueprint)
    local inventory = player.get_main_inventory()
    if not inventory or not blueprint.is_blueprint_setup() then return end
    local count
    for _, part in ipairs(blueprint.cost_to_build) do
        if part.count > 0 then
            local have = inventory.get_item_count {name = part.name, quality = part.quality}
            if have < part.count then return 'x0' end
            local n = math.floor(have / part.count)
            if not count or n < count then count = n end
        end
    end
    if count then return 'x' .. format_number(options, count) end
end

local function held(player, options)
    local stack = active_stack(player)
    if not stack then return end
    if stack.is_blueprint then return copies(player, options, stack) end
    if (stack.is_deconstruction_item or stack.is_upgrade_item) and options[PLANNERS].value then return end
    if stack.name == 'artillery-targeting-remote' and options[REMOTE].value then return end
    local inventory = player.get_main_inventory()
    if not inventory then return end
    local have = inventory.get_item_count {name = stack.name, quality = stack.quality}
    return format_number(options, stack.count + have)
end

-- Preview records cannot supply a cost yet. Persist just the waiters so
-- joining peers can restore the same subscription without reading game on load.
local wait_for_preview
local function cancel(index)
    local queue = storage.preview_queue
    if not (queue and queue[index]) then return end
    queue[index] = nil
    if not next(queue) then
        storage.preview_queue = nil
        script.on_event(defines.events.on_tick, nil)
    end
end

local function refresh(event)
    local index = event.player_index
    local player = game.get_player(index)
    if not (player and player.connected) then return cancel(index) end
    local options = player.mod_settings
    if options[DISABLED].value then
        cancel(index)
        return display(player)
    end
    local blueprint = blueprint_record(player)
    if blueprint and blueprint.is_preview then
        local queue = storage.preview_queue
        if not queue or not next(queue) then
            queue = {}
            storage.preview_queue = queue
            script.on_event(defines.events.on_tick, wait_for_preview)
        end
        queue[index] = queue[index] or game.tick
        return display(player)
    end
    cancel(index)
    if blueprint then return display(player, copies(player, options, blueprint)) end
    display(player, held(player, options))
end

wait_for_preview = function(event)
    for index, since in pairs(storage.preview_queue) do
        -- A remote library can take a long time. Retain the old boolean queue
        -- format on load and upgrade it on the next writable tick.
        if since == true then since = event.tick; storage.preview_queue[index] = since end
        if event.tick - since < 60 or event.tick % 30 == 0 then refresh {player_index = index} end
    end
end

events.on({defines.events.on_player_cursor_stack_changed, defines.events.on_player_main_inventory_changed,
    defines.events.on_player_ammo_inventory_changed, defines.events.on_player_armor_inventory_changed,
    defines.events.on_player_configured_blueprint, defines.events.on_player_joined_game}, refresh)
events.on({defines.events.on_player_removed, defines.events.on_player_left_game}, function(event) cancel(event.player_index) end)
events.on(defines.events.on_runtime_mod_setting_changed, function(event)
    local key = event.setting
    if event.player_index and (key == DISABLED or key == FORMAT or key == REMOTE or key == PLANNERS) then refresh(event) end
end)
events.on('on_load', function()
    if storage.preview_queue and next(storage.preview_queue) then script.on_event(defines.events.on_tick, wait_for_preview) end
end)
