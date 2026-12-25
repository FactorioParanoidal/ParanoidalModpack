local events = require('utils/events')
local lib = require('utils/lib')
local placement = require('scripts/ghost-placement')
local shortcut = 'toggle-ghost-revive'
local ENTITY = 'picker-revive-selected-ghosts-entity'
local TILE = 'picker-revive-selected-ghosts-tile'
local UPGRADE = 'picker-revive-selected-ghosts-upgrade'
local QUALITY = 'picker-revive-ignore-quality'

local families = {}
for family, members in pairs({
    rail = {'straight-rail', 'half-diagonal-rail', 'curved-rail-a', 'curved-rail-b',
        'elevated-straight-rail', 'elevated-half-diagonal-rail', 'elevated-curved-rail-a',
        'elevated-curved-rail-b', 'rail-ramp', 'rail-support', 'legacy-straight-rail',
        'legacy-curved-rail', 'rail-signal', 'rail-chain-signal'},
    belt = {'transport-belt', 'underground-belt', 'splitter'},
    pipe = {'pipe', 'pipe-to-ground'},
    inserter = {'inserter'},
}) do
    for _, name in ipairs(members) do families[name] = family end
end

local function can_handle(player, entity)
    if player.cheat_mode then return true end
    if entity.force ~= player.force and not entity.force.get_friend(player.force) then return false end
    local character = player.character
    return character and character.valid and character.surface_index == entity.surface_index
        and character.can_reach_entity(entity)
end

events.on(defines.events.on_built_entity, function(event)
    local entity = event.entity
    if not (entity and entity.valid) then return end
    if lib.ghosts[entity.type] or lib.box_size(entity.selection_box) == 0 then
        -- Do not immediately undo an intentional ghost placement from the cursor.
        local _, data = lib.get_player(event.player_index)
        data.next_revive_tick = event.tick + 1
    elseif entity.item_request_proxy then
        lib.satisfy_requests(game.get_player(event.player_index), entity)
    end
end)

events.on('picker-select', function(event)
    local player = game.get_player(event.player_index)
    local entity = player and player.selected
    if not (entity and entity.valid) or player.controller_type == defines.controllers.ghost then return end
    if entity.type == 'item-entity' then return player.mine_entity(entity) end
    local stack = player.cursor_stack
    if stack and not stack.valid_for_read and entity.item_request_proxy and can_handle(player, entity) then
        lib.satisfy_requests(player, entity)
    end
end)

local function build_direct(player, ghost)
    local direction, position, kind, name = ghost.direction, ghost.position, ghost.ghost_type, ghost.ghost_name
    local end_type
    if kind == 'underground-belt' then
        end_type = ghost.belt_to_ground_type
        if end_type == 'output' then direction = (direction + 8) % 16 end
    end
    local surface, force = ghost.surface, ghost.force
    player.build_from_cursor {position = position, direction = direction}
    -- Do not rotate a pre-existing endpoint after an unsuccessful build.
    if ghost.valid or not surface.valid or (not end_type and kind ~= 'pipe-to-ground') then return end
    local built = surface.find_entity(name, position)
    if not (built and built.valid and force.valid and built.force == force and player.valid and player.force == force) then return end
    if end_type then
        if built.belt_to_ground_type ~= end_type then built.rotate() end
    elseif built.direction ~= direction then
        built.direction = direction
    end
end

local function build_ghost(player, ghost, stack, better)
    if not placement.matches(stack.quality, ghost.quality, better) then return end
    local kind, prototype, placed = ghost.ghost_type, ghost.ghost_prototype, stack.prototype.place_result
    -- Elevated signals must be revived from their ghost, not rebuilt at ground level.
    if placed == prototype and kind ~= 'rail-signal' and kind ~= 'rail-chain-signal' then
        return build_direct(player, ghost)
    end
    if not can_handle(player, ghost) then return end
    local cost = placement.cost(prototype, stack.name)
    if cost and placement.from_cursor(player, ghost, stack, cost) then return end
    local family = families[kind]
    if family and ((placed and families[placed.type] == family) or (family == 'rail' and stack.type == 'rail-planner')) then
        placement.from_inventory(player, ghost, better)
    end
end

local function upgrade(player, entity, stack, better)
    local target, quality = entity.get_upgrade_target()
    if not target or not quality or not placement.matches(stack.quality, quality, better) then return end
    if stack.prototype.place_result == target then
        player.build_from_cursor {position = entity.position, direction = entity.direction}
    else
        local cost = placement.cost(target, stack.name)
        if cost and can_handle(player, entity) then placement.upgrade(player, entity, stack, target, cost) end
    end
end

events.on(defines.events.on_selected_entity_changed, function(event)
    local data = storage.players and storage.players[event.player_index]
    if not data or not data.ghost_revive or data.next_revive_tick == event.tick then return end
    local player = game.get_player(event.player_index)
    local selected, stack = player.selected, player.cursor_stack
    if not selected or not stack or not stack.valid_for_read or player.controller_type == defines.controllers.ghost
        or player.is_cursor_blueprint() then return end
    local options = player.mod_settings
    if selected.type == 'entity-ghost' then
        if options[ENTITY].value then build_ghost(player, selected, stack, options[QUALITY].value) end
    elseif selected.type == 'tile-ghost' then
        if options[TILE].value and lib.stack_is_ghost(stack, selected) and placement.matches(stack.quality, selected.quality, options[QUALITY].value) then
            player.build_from_cursor {position = selected.position, direction = selected.direction, terrain_building_size = 1}
        end
    elseif options[UPGRADE].value and selected.to_be_upgraded() then
        upgrade(player, selected, stack, options[QUALITY].value)
    end
end)

local function enabled(options)
    return options[ENTITY].value or options[TILE].value or options[UPGRADE].value
end

local function sync(player, data, reset)
    local allowed = enabled(player.mod_settings)
    if reset or not allowed or data.ghost_revive == nil then data.ghost_revive = allowed end
    player.set_shortcut_toggled(shortcut, data.ghost_revive)
end

local function toggle(event)
    if (event.prototype_name or event.input_name) ~= shortcut then return end
    local player, data = lib.get_player(event.player_index)
    if not enabled(player.mod_settings) then
        player.print({'picker-reviver.disabled'})
        return
    end
    data.ghost_revive = not data.ghost_revive
    player.set_shortcut_toggled(shortcut, data.ghost_revive)
end

events.on({shortcut, defines.events.on_lua_shortcut}, toggle)
events.on({defines.events.on_player_joined_game, defines.events.on_cutscene_cancelled}, function(event)
    sync(lib.get_player(event.player_index))
end)
events.on(defines.events.on_runtime_mod_setting_changed, function(event)
    if event.player_index and (event.setting == ENTITY or event.setting == TILE or event.setting == UPGRADE) then
        local player, data = lib.get_player(event.player_index)
        sync(player, data, true)
    end
end)
events.on({'on_init', 'on_configuration_changed'}, function()
    for index in pairs(game.players) do sync(lib.get_player(index)) end
end)
