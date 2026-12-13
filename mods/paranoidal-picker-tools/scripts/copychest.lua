-------------------------------------------------------------------------------
--[Copy Chest]--
-------------------------------------------------------------------------------
local events = require('utils/events')
local lib = require('utils/lib')
local interface = require('utils/interface')

local chest_types = {
    ['container'] = true,
    ['logistic-container'] = true,
    ['infinity-container'] = true,
    ['cargo-wagon'] = true
}

local api_check = 'picker_chest_contents_mover_check'

local function flying_text(player, text, position)
    return player.create_local_flying_text{text = text, position = position}
end

-- Copy on empty spot, nil copy_src
-- on paste, check for copy_src
-- Should allow stacking keybinds

local function copy_chest(event)
    local player, pdata = lib.get_player(event.player_index)
    local chest = player.selected

    if not chest then
        pdata.copy_src = nil
        return
    end

    if not chest_types[chest.type] then
        return flying_text(player, {'chest.containers'}, chest.position)
    end

    if storage.blacklisted_chests[chest.name] then
        return flying_text(player, {'chest.blacklisted', chest.localised_name}, chest.position)
    end

    local p_force, c_force = player.force, chest.force
    if not (p_force == c_force or c_force.name == 'neutral' or c_force.get_friend(p_force)) then
        return flying_text(player, {'cant-transfer-from-enemy-structures'}, chest.position)
    end

    local inventory = chest.get_inventory(defines.inventory.chest)
    if not inventory.is_empty() then
        pdata.copy_src = {
            inv = inventory,
            surface = chest.surface,
            ent = chest,
            tick = event.tick
        }
        return flying_text(player, {'chest.copy-src'}, chest.position)
    else
        return flying_text(player, {'chest.empty-src'}, chest.position)
    end
end
events.on('picker-copy-chest', copy_chest)

local function paste_chest(event)
    local player, pdata = lib.get_player(event.player_index)
    local chest = player.selected

    if not chest then
        return
    end

    if not (pdata.copy_src and pdata.copy_src.tick ~= event.tick) then
        return
    end

    if not chest_types[chest.type] then
        return flying_text(player, {'chest.containers'}, chest.position)
    end

    local p_force, c_force = player.force, chest.force
    if not (p_force == c_force or c_force.name == 'neutral' or c_force.get_friend(p_force)) then
        return flying_text(player, {'cant-transfer-to-enemy-structures'}, chest.position)
    end

    if storage.blacklisted_chests[chest.name] then
        return flying_text(player, {'chest.blacklisted', chest.localised_name}, chest.position)
    end

    if not (pdata.copy_src.inv and pdata.copy_src.inv.valid and not pdata.copy_src.inv.is_empty()) then
        pdata.copy_src = nil
        return flying_text(player, {'chest.no-copy-from'}, chest.position)
    end

    -- Paranoidal: both chests must be within the character's reach (remote view must not move items
    -- across the map). Cheat mode keeps the old behaviour.
    if not player.cheat_mode then
        local character = player.character
        local source = pdata.copy_src.ent
        if not (character and character.valid and source and source.valid
            and character.can_reach_entity(source) and character.can_reach_entity(chest)) then
            return flying_text(player, {'cant-reach'}, chest.position)
        end
    end

    if chest == pdata.copy_src.ent then
        return flying_text(player, {'chest.same-inventory'}, chest.position)
    end

	-- source chest not on same surface as destination chest
    if pdata.copy_src.surface ~= chest.surface and not settings.global['picker-copy-between-surfaces'].value then
        return flying_text(player, {'chest.not-same-surface'}, chest.position)
    end

	-- source or destination chest not on same surface as player
    if (pdata.copy_src.surface ~= player.physical_surface or chest.surface ~= player.physical_surface) and not settings.global['picker-copy-between-surfaces'].value then
        return flying_text(player, {'chest.player-not-same-surface'}, chest.position)
    end

    local interfaces = remote.interfaces
    for name in pairs(interfaces) do
        if interfaces[name][api_check] then
            if not remote.call(name, api_check, pdata.copy_src.ent, chest) then
                return
            end
        end
    end

    local moved = false
    local src = pdata.copy_src.inv
    for i = 1, #src do
        local stack = src[i]
        if stack.valid_for_read then
            local count = stack.count
            local inserted = chest.insert(stack)
            if inserted > 0 then
                stack.count = count - inserted
                moved = true
            end
        end
    end

    if src.is_empty() then
        pdata.copy_src = nil
        return flying_text(player, {'chest.all-moved'}, chest.position)
    elseif not moved then
        return flying_text(player, {'chest.none-moved'}, chest.position)
    else
        return flying_text(player, {'chest.some-moved'}, chest.position)
    end
end
events.on('picker-paste-chest', paste_chest)

local function update_storage()
    storage.blacklisted_chests = storage.blacklisted_chests or {}
end
events.on({'on_init', 'on_configuration_changed'}, update_storage)

function interface.set_blacklisted_chests(names, remove)
    storage.blacklisted_chests = storage.blacklisted_chests or {}
    if type(names) == 'string' then
        storage.blacklisted_chests[names] = (not remove and true) or nil
        return true
    elseif type(names) == 'table' then
        for _, name in pairs(names) do
            storage.blacklisted_chests[name] = (not remove and true) or nil
        end
        return true
    end
end

function interface.get_blacklisted_chests()
    storage.blacklisted_chests = storage.blacklisted_chests or {}
    return storage.blacklisted_chests
end
