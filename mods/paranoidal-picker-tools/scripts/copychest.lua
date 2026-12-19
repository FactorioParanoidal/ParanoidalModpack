-- Copy Chest. The clipboard identifies a source, not a frozen inventory or a
-- permission grant: a wagon can move and a force can change between keypresses.
local events = require('utils/events')
local lib = require('utils/lib')
local interface = require('utils/interface')
local inventory_id = {
    container = defines.inventory.chest,
    ['logistic-container'] = defines.inventory.chest,
    ['infinity-container'] = defines.inventory.chest,
    ['cargo-wagon'] = defines.inventory.cargo_wagon,
}
local api_check = 'picker_chest_contents_mover_check'

local function message(player, entity, key, argument)
    player.create_local_flying_text {text = {key, argument}, position = entity.position}
end

local function inventory(player, chest, source, at)
    local id = inventory_id[chest.type]
    if not id then return message(player, at, 'chest.containers') end
    if storage.blacklisted_chests[chest.name] then
        return message(player, at, 'chest.blacklisted', chest.localised_name)
    end
    local force = chest.force
    if force ~= player.force and force.name ~= 'neutral' and not force.get_friend(player.force) then
        return message(player, at, source and 'cant-transfer-from-enemy-structures' or 'cant-transfer-to-enemy-structures')
    end
    return chest.get_inventory(id)
end

events.on('picker-copy-chest', function(event)
    local player, data = lib.get_player(event.player_index)
    local chest = player.selected
    data.copy_src = nil
    if not chest then return end
    local source = inventory(player, chest, true, chest)
    if not source then return end
    if source.is_empty() then return message(player, chest, 'chest.empty-src') end
    data.copy_src = {ent = chest, tick = event.tick}
    message(player, chest, 'chest.copy-src')
end)

local function endpoints(player, data, chest)
    local from = data.copy_src and data.copy_src.ent
    if not (from and from.valid) then
        data.copy_src = nil
        return message(player, chest, 'chest.no-copy-from')
    end
    if from == chest then return message(player, chest, 'chest.same-inventory') end
    local target = inventory(player, chest, false, chest)
    if not target then return end
    local source = inventory(player, from, true, chest)
    if not source then return end
    if source == target then return message(player, chest, 'chest.same-inventory') end
    if source.is_empty() then
        data.copy_src = nil
        return message(player, chest, 'chest.no-copy-from')
    end
    -- Keep Paranoidal's physical reach restriction even in remote view.
    if not player.cheat_mode then
        local body = player.character
        if not (body and body.valid and body.can_reach_entity(from) and body.can_reach_entity(chest)) then
            return message(player, chest, 'cant-reach')
        end
    end
    if not settings.global['picker-copy-between-surfaces'].value then
        if from.surface_index ~= chest.surface_index then return message(player, chest, 'chest.not-same-surface') end
        if chest.surface_index ~= player.physical_surface_index then return message(player, chest, 'chest.player-not-same-surface') end
    end
    return source, target
end

events.on('picker-paste-chest', function(event)
    local player, data = lib.get_player(event.player_index)
    local chest, clip = player.selected, data.copy_src
    if not (chest and clip) or clip.tick == event.tick then return end
    local source, target = endpoints(player, data, chest)
    if not source then return end
    for name, methods in pairs(remote.interfaces) do
        if methods[api_check] then
            if not remote.call(name, api_check, clip.ent, chest) then return end
            if not (player.valid and chest.valid and data.copy_src == clip) then return end
            source, target = endpoints(player, data, chest)
            if not source then return end
        end
    end
    local moved = target.transfer_from_inventory(source)
    if source.is_empty() then
        data.copy_src = nil
        message(player, chest, 'chest.all-moved')
    else
        message(player, chest, moved == 0 and 'chest.none-moved' or 'chest.some-moved')
    end
end)

local function update_storage()
    storage.blacklisted_chests = storage.blacklisted_chests or {}
end
events.on({'on_init', 'on_configuration_changed'}, update_storage)

function interface.set_blacklisted_chests(names, remove)
    if type(names) == 'string' then names = {names} end
    if type(names) ~= 'table' then return end
    for _, name in pairs(names) do if type(name) ~= 'string' then return false end end
    update_storage()
    for _, name in pairs(names) do storage.blacklisted_chests[name] = not remove or nil end
    return true
end

function interface.get_blacklisted_chests()
    update_storage()
    return storage.blacklisted_chests
end
