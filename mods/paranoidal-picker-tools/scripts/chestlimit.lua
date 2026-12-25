local events = require('utils/events')
local lib = require('utils/lib')
local Pad = require('utils/adjustmentpad')

local inventories = {
    container = defines.inventory.chest, ['logistic-container'] = defines.inventory.chest,
    ['infinity-container'] = defines.inventory.chest, ['cargo-wagon'] = defines.inventory.cargo_wagon,
}

local function limit(value)
    local n = tonumber(value)
    if not n or n <= 0 or n >= math.huge then return 0 end
    return math.min(65536, math.floor(n))
end

local function edit_limit(event)
    local player, pdata = lib.get_player(event.player_index)
    local stack = player.cursor_stack
    local placed = stack and stack.valid_for_read and stack.prototype.place_result
    if not (placed and inventories[placed.type] and player.mod_settings['picker-use-bar-limit'].value) then
        Pad.remove_gui(player, 'chestlimit_frame_main')
        return
    end
    pdata.chests = pdata.chests or {}
    local bar = limit(pdata.chests[stack.name])
    local element = event.element
    if element and element.name == 'chestlimit_text_box' then
        bar = limit(element.text)
    elseif element and element.name == 'chestlimit_btn_reset' then
        bar = 0
    elseif type(event.change) == 'number' then
        bar = limit(bar + event.change)
    end
    pdata.chests[stack.name] = bar > 0 and bar or nil
    local pad = Pad.get_or_create_adjustment_pad(player, 'chestlimit')
    pad.chestlimit_text_box.text = tostring(bar)
    pad.chestlimit_btn_reset.enabled = bar > 0
end
Pad.register_events('chestlimit', edit_limit, {defines.events.on_player_cursor_stack_changed})
events.on(defines.events.on_runtime_mod_setting_changed, function(event)
    if event.setting == 'picker-use-bar-limit' and event.player_index then edit_limit(event) end
end)

events.on(defines.events.on_built_entity, function(event)
    local entity = event.entity
    local inventory_id = entity.valid and inventories[entity.type]
    if not inventory_id then return end
    local player, pdata = lib.get_player(event.player_index)
    if not (pdata.chests and player.mod_settings['picker-use-bar-limit'].value) then return end
    -- Preferences are keyed by placing item, not the name of its placed entity.
    -- Use the actual consumed stack where multiple items share a place_result.
    local name = entity.name
    local consumed = event.consumed_items
    for i = 1, #consumed do
        local stack = consumed[i]
        local placed = stack.valid_for_read and stack.prototype.place_result
        if placed and placed.name == entity.name then name = stack.name; break end
    end
    local bar = limit(pdata.chests[name])
    if bar == 0 then return end
    local inventory = entity.get_inventory(inventory_id)
    if not (inventory and inventory.supports_bar()) then return end
    if bar >= #inventory then inventory.set_bar() else inventory.set_bar(bar + 1) end
end)
