-- Common admission, payment and launch path for manual and automatic emitters.
local config = require('config')
local requests = require('scripts/requests')
local payment = require('scripts/build-payment')
local refunds = require('scripts/refunds')
local flights = require('scripts/flights')
local impacts = require('scripts/impacts')
local events = require('scripts/events')
local M = {}
NanobotsCommon = M

local mobile = {car=true, ['spider-vehicle']=true, locomotive=true, ['cargo-wagon']=true,
    ['fluid-wagon']=true, ['artillery-wagon']=true}
local rail = {['straight-rail']=true, ['half-diagonal-rail']=true, ['curved-rail-a']=true, ['curved-rail-b']=true,
    ['elevated-straight-rail']=true, ['elevated-half-diagonal-rail']=true, ['elevated-curved-rail-a']=true,
    ['elevated-curved-rail-b']=true, ['legacy-straight-rail']=true, ['legacy-curved-rail']=true}
local pds_bodies = {['memory-unit']=true, ['fluid-memory-unit']=true, ['logistic-memory-unit-passive-provider']=true,
    ['logistic-memory-unit-storage']=true, ['logistic-memory-unit-buffer']=true, ['logistic-memory-unit-requester']=true}
local auto_effects = {
    repair={'nano-cloud-small-repair', 'nano-projectile-repair'},
    destroy_tree={'nano-cloud-small-termites', 'nano-projectile-termites'},
    destroy_rock={'nano-cloud-small-lithotrophs', 'nano-projectile-lithotrophs'},
}
local CLIFF_COST = {{name='cliff-explosives', count=1}}
local PAVE_COST = {{name='landfill', count=1}}
local placement_costs = {}

-- Keep alternatives in prototype order. A packed PDS unit cannot transfer its
-- stock through ghost.revive or a script-created fast replacement.
local function costs_for(prototype, quality)
    if not (prototype and quality) then return {} end
    local kind = prototype.object_name
    local by_name = placement_costs[kind]
    if not by_name then by_name = {}; placement_costs[kind] = by_name end
    local by_quality = by_name[prototype.name]
    if not by_quality then by_quality = {}; by_name[prototype.name] = by_quality end
    local name = quality.name
    if not by_quality[name] then
        local costs = {}
        local packed = script.active_mods['paranoidal-deep-storage'] and pds_bodies[prototype.name] and prototype.name..'-with-tags'
        for _, entry in ipairs(prototype.items_to_place_this or {}) do
            if entry.name ~= packed then costs[#costs+1] = {name=entry.name, quality=name, count=entry.count} end
        end
        by_quality[name] = costs
    end
    return by_quality[name]
end

local function cliff_cost(player)
    local tech = player.force.technologies
    local extra = tech['nanobots-cliff']
    -- The startup option hides the technology; prior research remains effective.
    if extra and extra.researched then
        return config.USABLE_EXPLOSIVES
    end
    local conventional = tech['cliff-explosives']
    if conventional and conventional.researched then return CLIFF_COST end
end

local function can_repair(entity, kind, damaged)
    if not damaged and (entity.get_health_ratio() or 1) >= 1 then return false end
    if entity.has_flag('not-repairable') or kind:find('robot', 1, true) then return false end
    if rail[kind] and not entity.minable then return false end
    if mobile[kind] and entity.speed ~= 0 then return false end
    return next(entity.prototype.collision_mask.layers) ~= nil
end

local function obstructed(ghost)
    return ghost.surface.count_entities_filtered{name='item-on-ground', area=ghost.selection_box, limit=1} > 0
end

-- Use the oriented world-space selection box, not an untranslated prototype
-- rectangle. Select one physical drop, without cloning every stack below it.
local function ground_target(ghost, player, require_space)
    local bag = require_space and player.get_main_inventory()
    if require_space and not bag then return end
    for _, item in pairs(ghost.surface.find_entities_filtered{name='item-on-ground', area=ghost.selection_box}) do
        if item.valid and item.minable and item.stack.valid_for_read and not flights.pending(item.position, item.surface_index)
            and (not bag or bag.get_insertable_count(item.stack) >= item.stack.count) then return item end
    end
end

function M.get_constructor_target_type(entity, player, known_damaged)
    if not entity.valid then return end
    if entity.to_be_deconstructed() then
        if not impacts.marked(entity, player) then return end
        if entity.type == 'cliff' then return 'explode_cliff' end
        if not entity.minable then return end
        return requests.has_contents(entity) and 'empty' or 'deconstruct'
    end
    if entity.force_index ~= player.force_index then return end
    if entity.to_be_upgraded() then return 'upgrade' end
    local kind = entity.type
    if kind == 'entity-ghost' then return obstructed(entity) and 'clear_ground' or 'build' end
    if kind == 'tile-ghost' then
        if not settings.get_player_settings(player)['nanobots-nano-build-tiles'].value then return end
        local old = entity.surface.get_tile(entity.position).prototype
        if old.mineable_properties.minable and old.is_foundation == entity.ghost_prototype.is_foundation then return 'upgrade_tile' end
        return 'build_tile'
    end
    if kind == 'item-request-proxy' then
        for _, plan in ipairs(entity.removal_plan) do
            if plan.items.in_inventory and plan.items.in_inventory[1] then return 'removal_request' end
        end
        if entity.insert_plan[1] then return 'insert_request' end
        return
    end
    if can_repair(entity, kind, known_damaged) then return 'repair' end
end

function M.get_leveler_target_type(entity, player)
    if not entity.valid then return end
    if entity.object_name == 'LuaTile' then
        if entity.collides_with('water_tile') and settings.get_player_settings(player)['nanobots-levelers-place-landfill'].value then
            return 'fill_water'
        end
        return
    end
    local kind = entity.type
    if kind == 'tree' then return 'destroy_tree'
    elseif kind == 'simple-entity' and entity.prototype.count_as_rock_for_filtered_deconstruction then return 'destroy_rock'
    elseif kind == 'cliff' and (not settings.get_player_settings(player)['nanobots-levelers-only-targeted-cliffs'].value
        or impacts.marked(entity, player)) then return 'explode_cliff' end
end

function is_valid_nanobot_target(target, action, player)
    if not (target and target.valid and player and player.valid and player.character) then return false end
    if target.surface ~= player.character.surface or flights.pending(target.position, target.surface.index) then return false end
    if action == 'deconstruct' or action == 'empty' then
        return target.minable and impacts.marked(target, player)
    elseif action == 'explode_cliff' then
        local pdata = storage.players[player.index]
        return cliff_cost(player) ~= nil and pdata and not (pdata.cliff_bomb and pdata.cliff_bomb.valid)
    elseif action == 'upgrade' then
        local proto, quality = target.get_upgrade_target()
        return proto and quality and (proto.name ~= target.name or quality ~= target.quality)
    elseif action == 'build' then
        -- can_place_entity takes an EntityID, position, direction and force; no quality parameter.
        return target.surface.can_place_entity{name=target.ghost_name, position=target.position, direction=target.direction, force=target.force}
    elseif action == 'clear_ground' then
        return ground_target(target, player, false) ~= nil
    elseif action == 'removal_request' or action == 'insert_request' then
        return requests.target(target, player) ~= nil
    end
    local effect = auto_effects[action]
    if effect then
        if action ~= 'repair' and target.to_be_deconstructed() and
            not settings.get_player_settings(player)['nanobots-levelers-destroy-targeted-nature'].value then return false end
        return target.surface.count_entities_filtered{name=effect[1], position=target.position, limit=1} == 0
    end
    return action == 'build_tile' or action == 'upgrade_tile' or action == 'fill_water'
end

local function action_cost(target, action, player)
    if action == 'build' or action == 'build_tile' or action == 'upgrade_tile' then
        return costs_for(target.ghost_prototype, target.quality)
    elseif action == 'upgrade' then return costs_for(target.get_upgrade_target())
    elseif action == 'explode_cliff' then return cliff_cost(player)
    elseif action == 'fill_water' then return PAVE_COST end
end

function has_supplies_for_nanobot_action(target, action, player)
    if player.cheat_mode or auto_effects[action] or action == 'deconstruct' then return true end
    if action == 'empty' then return requests.can_empty(target, player) end
    if action == 'insert_request' then return requests.can_insert(target, player) end
    if action == 'removal_request' then return requests.can_remove(target, player) end
    if action == 'clear_ground' then return ground_target(target, player, true) ~= nil end
    local costs = action_cost(target, action, player)
    return costs and payment.can_pay(player.get_main_inventory(), costs) or false
end

local function debit(target, action, player)
    if player.cheat_mode then return {} end
    local costs = action_cost(target, action, player)
    if not costs then return end
    local data, complete = payment.take(player.get_main_inventory(), costs, action == 'upgrade')
    if complete then return data end
    if data then
        data.player = player
        refunds.refund(data, target.surface.index, target.position)
    end
end

local function construct(target, action, player)
    local upgrade = action == 'upgrade' or action == 'upgrade_tile'
    local proto, quality
    if action == 'upgrade' then
        proto, quality = target.get_upgrade_target()
    else
        proto, quality = target.ghost_prototype, target.quality
    end
    if not (proto and quality and target.force_index == player.force_index) then return false end
    if action == 'build' and obstructed(target) then return false end
    local data = debit(target, action, player)
    if not data then return false end
    data.type, data.target_name, data.target_quality = action, proto.name, quality.name
    if action == 'upgrade' then data.entity = target else data.ghost = target end
    if target.type == 'tile-ghost' then data.old_tile = target.surface.get_tile(target.position).name end
    return flights.launch(target, player, data, upgrade and 'nano-projectile-upgraders' or 'nano-projectile-constructors')
end

local function clear(target, player, ground)
    local entity = target
    if ground then entity = ground_target(target, player, true) end
    if not (entity and entity.valid and entity.minable) then return false end
    local data = {type='deconstruct', entity=entity, ground=ground}
    if ground then
        if entity.type ~= 'item-entity' then return false end
        data.target_name, data.target_quality = entity.stack.name, entity.stack.quality.name
    elseif entity.name == 'deconstructible-tile-proxy' then
        data.old_tile = entity.surface.get_tile(entity.position).name
    end
    return flights.launch(entity, player, data, 'nano-projectile-deconstructors')
end

local function demolish(target, player)
    local pdata = storage.players[player.index]
    if not pdata or pdata.cliff_bomb and pdata.cliff_bomb.valid then return false end
    local data = debit(target, 'explode_cliff', player)
    if not data then return false end
    local surface, pos = target.surface, target.position
    local ok, bomb = pcall(flights.shoot, surface, 'nano-projectile-cliff-bomb', player.character, pos)
    if ok and bomb and bomb.valid then
        payment.consume(data)
        pdata.cliff_bomb = bomb
        return true
    end
    data.player = player
    refunds.refund(data, surface.index, pos)
    if not ok then events.report_error(bomb) end
    return false
end

function perform_nanobot_action(target, action, player)
    if not (target.valid and player.character and target.surface == player.character.surface) then return false end
    if action == 'build' or action == 'build_tile' or action == 'upgrade' or action == 'upgrade_tile' then
        return construct(target, action, player)
    elseif action == 'deconstruct' or action == 'clear_ground' then
        return clear(target, player, action == 'clear_ground')
    elseif action == 'explode_cliff' then return demolish(target, player)
    elseif action == 'fill_water' then
        if not target.collides_with('water_tile') then return false end
        local data = debit(target, action, player)
        if not data then return false end
        data.type, data.tile, data.old_tile = 'pave', target, target.name
        return flights.launch(target, player, data, 'nano-projectile-pavers')
    elseif auto_effects[action] then
        return flights.launch(target, player, {type=action}, auto_effects[action][2])
    elseif action == 'empty' or action == 'removal_request' or action == 'insert_request' then
        local entity = action == 'empty' and target or target.proxy_target
        if not (entity and entity.valid) then return false end
        local surface, pos, actor = entity.surface, entity.position, player.character
        local insert = action == 'insert_request'
        local worked
        if action == 'empty' then worked = requests.empty(entity, player)
        else worked = requests.process(target, player, insert, refunds.refund) end
        if worked and actor.valid and surface.valid and actor.surface == surface then
            flights.shoot(surface, insert and 'nano-projectile-fillers' or 'nano-projectile-emptyers', actor, pos)
        end
        return worked
    end
    return false
end

function M.ammo(character)
    if not (character and character.valid) then return end
    local index = character.selected_gun_index
    local guns = character.get_inventory(defines.inventory.character_guns)
    local gun = index and index > 0 and guns and index <= #guns and guns[index]
    if not (gun and gun.valid_for_read and gun.name == 'gun-nano-emitter') then return end
    local slots = character.get_inventory(defines.inventory.character_ammo)
    local ammo = slots and index <= #slots and slots[index]
    if ammo and ammo.valid_for_read then
        local name = ammo.name
        if name == 'ammo-nano-constructors' or name == 'ammo-nano-levelers' then return ammo, name end
    end
end

function get_ammo_radius(player, ammo)
    local pdata = storage.players[player.index]
    local modifier = player.force.get_ammo_damage_modifier(ammo.prototype.ammo_category.name)
    local radius = config.BOT_RADIUS[math.max(0, math.min(4, math.floor(modifier)))]
    return math.min(radius, pdata and pdata.ranges and pdata.ranges[ammo.name] or radius)
end

function ammo_drain(player, ammo, amount, expected)
    if not (player and player.valid) then return false end
    if player.cheat_mode then return true end
    if not (ammo and ammo.valid and ammo.valid_for_read) or (expected and ammo.name ~= expected) then return false end
    local name, quality = ammo.name, ammo.quality.name
    ammo.drain_ammo(amount or 1)
    if ammo.valid and not ammo.valid_for_read then
        local bag = player.get_main_inventory()
        local next_stack = bag and bag.find_item_stack{name=name, quality=quality}
        if not next_stack and bag and quality ~= 'normal' then next_stack = bag.find_item_stack(name) end
        if next_stack then ammo.swap_stack(next_stack) end
    end
    return true
end

return M
