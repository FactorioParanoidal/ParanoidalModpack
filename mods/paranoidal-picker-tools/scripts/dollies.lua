-------------------------------------------------------------------------------
-- Even Pickier Dollies 2.7.5 by hgschmie (MIT), based on Picker Dollies by Nexela.
-- Keep the PickerDollies remote and the original movement event payload.
-------------------------------------------------------------------------------
local events = require('utils/events')
local tools = require('scripts/dollies/tools')
local const = require('scripts/dollies/constants')
local config = require('scripts/dollies/settings')
local transporter = require('scripts/dollies/transporter')
local event_id = script.generate_event_name()
remote.add_interface(const.api_name, require('scripts/dollies/remote')(event_id))

local function ensure_lists()
    local blacklist, oblong = storage.blacklist_names or {}, storage.oblong_names or {}
    storage.blacklist_names, storage.oblong_names = blacklist, oblong
    for name in pairs(const.blacklist_names) do blacklist[name] = true end
    for name, distance in pairs(const.oblong_names) do
        if oblong[name] == nil then oblong[name] = distance end
    end
    for name in pairs(blacklist) do
        if not prototypes.entity[name] then blacklist[name] = nil end
    end
    for name, distance in pairs(oblong) do
        if not prototypes.entity[name] then oblong[name] = nil
        elseif type(distance) ~= 'number' then oblong[name] = 0.5 end
    end
end

events.on({'on_init', 'on_configuration_changed'}, ensure_lists)

local function failure(player, entity)
    local cheat = player.cheat_mode
    if not cheat then
        if player.controller_type == defines.controllers.remote then
            if not config.get_remote_move() then return 'picker-dollies.cant-remote-move' end
        elseif not player.can_reach_entity(entity) then
            return 'cant-reach'
        end
        if entity.force ~= player.force then return 'picker-dollies.wrong-force' end
        if entity.type == 'entity-ghost' and not config.get_ghost_move() then return 'picker-dollies.cant-be-teleported' end
    end
    if not tools.allow_moving(entity, cheat) then return 'picker-dollies.cant-be-teleported' end
    if entity.type == 'rocket-silo' and entity.surface.find_entity('rocket-silo-rocket', entity.position) then
        return 'picker-dollies.rocket-present'
    end
end

local function debug_box(player, box, color)
    rendering.draw_rectangle {
        surface = player.surface, players = {player.index}, color = color,
        left_top = box.left_top, right_bottom = box.right_bottom, time_to_live = 120,
    }
end

-- Successful pickups remain in the player's inventory. The optional destruction of
-- uncollected stacks, however, must wait until the move and the wire check commit.
local function clear_floor(player, entity, area, held)
    if entity.type == 'entity-ghost' then return true end
    local surface, force, start = entity.surface, entity.force, entity.position
    for _, item in pairs(surface.find_entities_filtered {type = 'item-entity', area = area}) do
        if item.valid then
            local mined = player.mine_entity(item)
            -- Mining can raise other mods' handlers immediately.
            if not (entity.valid and player.valid and surface.valid and entity.surface == surface and entity.force == force
                and entity.position.x == start.x and entity.position.y == start.y) then return false end
            if not mined and item.valid then
                if not config.get_item_destroy() or item.surface ~= surface or not item.stack.valid_for_read
                    or player.can_insert(item.stack) then return false end
                local buffer = game.create_inventory(1)
                held[#held + 1] = {buffer = buffer, position = item.position}
                if not buffer[1].transfer_stack(item.stack) then return false end
                if item.valid and not item.destroy() then return false end
            end
        end
    end
    return true
end

local function settle_floor(held, surface, committed)
    for _, row in ipairs(held) do
        local stack = row.buffer[1]
        if not committed and stack.valid_for_read and surface.valid then
            surface.spill_item_stack {position = row.position, stack = stack, drop_full_stack = true,
                allow_belts = false, use_start_position_on_failure = true}
        end
        row.buffer.destroy()
    end
end

local function move(player, data, tick, direction, distance, entity, rotate)
    local start, facing, unit = entity.position, entity.direction, entity.unit_number
    local surface, old_box = entity.surface, entity.bounding_box
    local name = entity.type == 'entity-ghost' and entity.ghost_localised_name or entity.localised_name
    local held = {}
    local function reject(key)
        if rotate and entity.valid and entity.direction == rotate then entity.direction = facing end
        settle_floor(held, surface, false)
        if player.valid then tools.flying_text(player, {key, name}, start) end
    end

    if rotate then entity.direction = rotate end
    local target, area = tools.target(entity, direction, distance)
    if config.get_debug(player) then
        debug_box(player, old_box, {r = 0.3, g = 1, b = 0.3})
        debug_box(player, area, {r = 1, g = 0.3, b = 0.3})
    end
    local ignore = config.get_allow_ignore_collisions() and config.get_ignore_collisions(player)
    if not ignore and tools.has_collision(entity, area) then return reject('picker-dollies.no-room') end
    if not clear_floor(player, entity, area, held) then return reject('picker-dollies.no-room') end
    local proxy = entity.item_request_proxy
    local moved = entity
    local check = ignore and defines.build_check_type.script or defines.build_check_type.ghost_revive
    -- Move only once. Notify listeners only after the wire check succeeds;
    -- a failed tentative move is private and can still be rolled back.
    if entity.teleport(target, nil, false, false, check) then
        if not tools.can_wires_reach(entity) then
            if not entity.teleport(start, nil, false, false) then return reject('picker-dollies.teleport-problem') end
            return reject('picker-dollies.wires-maxed')
        end
        script.raise_script_teleported {entity = entity, old_position = start, old_surface_index = surface.index}
        -- Paired entities may reject the move or replace a shell in that event.
        if not (player.valid and entity.valid) or entity.surface ~= surface then
            settle_floor(held, surface, false)
            return
        end
        local actual = entity.position
        if actual.x == start.x and actual.y == start.y and (target.x ~= start.x or target.y ~= start.y) then
            return reject('picker-dollies.no-room')
        end
        if proxy and proxy.valid and proxy.proxy_target == entity then proxy.teleport(actual) end
    elseif config.get_transporter_mode() and const.whitelist_transporter_mode_types[entity.type] then
        local reason
        moved, reason = transporter.move(entity, player, target)
        if not moved then return reject(reason) end
    else
        return reject(const.whitelist_transporter_mode_types[entity.type] and 'picker-dollies.cant-be-teleported' or 'picker-dollies.no-room')
    end

    local actual = moved.position
    settle_floor(held, surface, actual.x == target.x and actual.y == target.y)
    tools.save_entity(data, moved, tick)
    pcall(function() moved.last_user = player end)
    tools.reconnect(moved, old_box)
    script.raise_event(event_id, {
        player_index = player.index, moved_entity = moved, start_pos = start,
        start_direction = facing, start_unit_number = unit, tick = game.tick, name = event_id,
    })
    if player.valid then player.play_sound {path = 'utility/rotated_medium'} end
end

local function action(event)
    local player = game.get_player(event.player_index)
    if not player then return end
    local stack = player.cursor_stack
    if not stack or stack.valid_for_read or player.cursor_ghost or player.cursor_record then return end
    local input = event.input_name
    local saved_rotation = input == 'dolly-rotate-saved' or input == 'dolly-rotate-saved-reverse'
    if saved_rotation and player.selected then return end
    local data = tools.pdata(player.index)
    local entity = tools.get_entity_to_move(player, data, event.tick, config.get_save_entity(player))
    if not entity then return end
    local direction, distance, rotate = const.input_to_direction[input], 1, nil
    if not direction then
        if not entity.supports_direction then return end
        if not saved_rotation then
            distance = storage.oblong_names[entity.name]
            if not distance then return end
            rotate = (entity.direction + (input == 'dolly-rotate-rectangle-reverse' and -4 or 4)) % 16
            direction = const.oblong_diags[rotate]
            if not direction then return end
        end
    end
    local reason = failure(player, entity)
    if reason then
        local name = entity.type == 'entity-ghost' and entity.ghost_localised_name or entity.localised_name
        return tools.flying_text(player, {reason, name}, entity.position)
    end
    if saved_rotation then
        if entity.rotate {reverse = input == 'dolly-rotate-saved-reverse', by_player = player} and entity.valid then
            tools.save_entity(data, entity, event.tick)
        end
    else
        move(player, data, event.tick, direction, distance, entity, rotate)
    end
end

events.on({'dolly-move-north', 'dolly-move-east', 'dolly-move-south', 'dolly-move-west',
    'dolly-rotate-rectangle', 'dolly-rotate-rectangle-reverse', 'dolly-rotate-saved', 'dolly-rotate-saved-reverse'}, action)
events.on(defines.events.on_selected_entity_changed, function(event)
    local data = storage.dollies and storage.dollies[event.player_index]
    if not (data and data.dolly) then return end
    local player = game.get_player(event.player_index)
    if player and player.selected and config.get_clear_entity(player) and player.selected ~= data.dolly then
        tools.save_entity(data, nil)
    end
end)
events.on({defines.events.on_player_cursor_stack_changed, defines.events.on_player_changed_surface,
    defines.events.on_player_changed_force, defines.events.on_player_removed}, function(event)
    if storage.dollies then storage.dollies[event.player_index] = nil end
end)
