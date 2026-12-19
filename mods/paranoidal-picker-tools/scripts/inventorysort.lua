-------------------------------------------------------------------------------
--[Auto Sort Containers]--
-------------------------------------------------------------------------------
local events = require('utils/events')

local inventories = {
    car = defines.inventory.car_trunk,
    ['cargo-wagon'] = defines.inventory.cargo_wagon,
    container = defines.inventory.chest,
    ['logistic-container'] = defines.inventory.chest,
    ['spider-vehicle'] = defines.inventory.spider_trunk,
}

local function sort_inventory(event)
    local player = game.get_player(event.player_index)
    if not player then return end
    local manual = event.input_name == 'picker-manual-inventory-sort'
    local inventory
    if manual and player.opened_self then
        inventory = player.get_main_inventory()
    elseif player.opened_gui_type == defines.gui_type.entity and
            (manual or player.mod_settings['picker-auto-sort-inventory'].value) then
        local entity = player.opened
        local index = entity and entity.valid and inventories[entity.type]
        if index then inventory = entity.get_inventory(index) end
    end
    if inventory then inventory.sort_and_merge() end
end

events.on({'picker-manual-inventory-sort', defines.events.on_gui_opened}, sort_inventory)
