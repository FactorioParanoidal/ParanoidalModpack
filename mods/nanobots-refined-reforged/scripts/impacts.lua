-- Resolve a claimed flight against the launch snapshot. Publish successful
-- placements only after settling the debit and initialising condition.
local events = require('scripts/events')
local flights = require('scripts/flights')
local payment = require('scripts/build-payment')
local refunds = require('scripts/refunds')
local requests = require('scripts/requests')
local same_position = flights.same_position
local M = {}

function M.marked(entity, player)
    if not entity.to_be_deconstructed() then return false end
    if entity.name == 'deconstructible-tile-proxy' then
        return entity.surface.get_tile(entity.position).to_be_deconstructed(player.force)
    end
    return entity.is_registered_for_deconstruction(player.force)
end

local function actor_current(data)
    local player, actor = data.player, data.actor
    return player.valid and actor.valid and player.character == actor and actor.surface_index == data.surface_index
        and (not data.force_index or data.force_index == player.force_index)
end

local function matches(entity, data)
    return entity and entity.valid and entity.surface_index == data.surface_index and same_position(entity.position, data.position)
end

local function same_ghost(data)
    local ghost = data.ghost
    return matches(ghost, data) and ghost.force_index == data.player.force_index and not ghost.to_be_deconstructed()
        and (not data.target_name or ghost.ghost_name == data.target_name)
        and (not data.target_quality or ghost.quality.name == data.target_quality)
end

local function settle_entity(data, entity)
    local condition = data.item and data.item.health
    payment.consume(data)
    if not (entity and entity.valid) then return false end
    if condition and entity.health and entity.health > 0 then entity.health = math.max(1, condition * entity.max_health) end
    return true
end

local function publish_tile(data, name, position)
    payment.consume(data)
    script.raise_script_set_tiles{surface_index=data.surface_index, tiles={{name=name, position=position}}}
    return true
end

local function build(data)
    if not same_ghost(data) then return false end
    local ghost = data.ghost
    local tile = ghost.name == 'tile-ghost'
    if tile ~= (data.type ~= 'build') then return false end
    local tile_position, tile_name, tags
    if tile then
        local old = ghost.surface.get_tile(ghost.position)
        if data.old_tile and data.old_tile ~= old.name then return false end
        tile_position, tile_name = old.position, ghost.ghost_name
    else
        tags = ghost.tags
        -- New drops may carry item data; the simple item list from revive
        -- cannot describe it. Let a later ground-clear action move them first.
        if ghost.surface.count_entities_filtered{area=ghost.selection_box, name='item-on-ground', limit=1} > 0 then return false end
    end
    local overflow, entity = ghost.revive{raise_revive=false}
    if not overflow then return false end
    if tile then
        publish_tile(data, tile_name, tile_position)
    elseif settle_entity(data, entity) then
        if overflow[1] then refunds.overflow(overflow, data) end
        if entity.valid then script.raise_script_revive{entity=entity, tags=tags} end
        return true
    end
    if overflow[1] then refunds.overflow(overflow, data) end
    return true
end

local function upgrade_tile(data)
    if not same_ghost(data) or data.ghost.name ~= 'tile-ghost' then return false end
    local surface = data.ghost.surface
    local old = surface.get_tile(data.position)
    if data.old_tile and data.old_tile ~= old.name then return false end
    if not old.prototype.mineable_properties.minable or old.prototype.is_foundation ~= data.ghost.ghost_prototype.is_foundation then return false end
    local underneath = old.hidden_tile
    if not data.player.mine_tile(old) then return false end
    -- Mining sends synchronous events. Do not pave a replacement from a
    -- listener, or destroy colliding entities to force the second step.
    if not (surface.valid and actor_current(data) and same_ghost(data)) then return false end
    local exposed = surface.get_tile(data.position)
    if underneath and exposed.name ~= underneath then return false end
    data.old_tile = exposed.name
    return build(data)
end

local function upgrade(data)
    if data.type == 'upgrade_tile' then return upgrade_tile(data) end
    local old, player = data.entity, data.player
    if not matches(old, data) or old.force_index ~= player.force_index or not old.to_be_upgraded() or old.to_be_deconstructed() then return false end
    local proto, quality = old.get_upgrade_target()
    if not (proto and quality and proto.name == data.target_name and quality.name == data.target_quality) then return false end
    local surface = old.surface
    local params = {name=proto.name, position=data.position, direction=old.direction, force=player.force}
    -- can_fast_replace has no quality argument. An upgrade of the same
    -- prototype may be a change of quality only.
    if old.name ~= proto.name and not surface.can_fast_replace(params) then return false end
    params.fast_replace, params.quality, params.player = true, quality, player
    params.spill, params.move_stuck_players = true, true
    params.create_build_effect_smoke = true
    if old.type == 'underground-belt' then params.type = old.belt_to_ground_type end
    if data.payment_box and data.item.count == 1 then params.item = data.payment_box[1] end
    local replacement = surface.create_entity(params)
    if not replacement then return false end
    if settle_entity(data, replacement) then
        script.raise_script_built{entity=replacement}
        if replacement.valid then
            surface.play_sound{path='entity-build/'..replacement.name, position=replacement.position}
        end
    end
    return true
end

local function deconstruct(data)
    local entity, player = data.entity, data.player
    if not matches(entity, data) or not entity.minable then return false end
    if data.ground then
        if entity.type ~= 'item-entity' or not entity.stack.valid_for_read or entity.stack.name ~= data.target_name
            or entity.stack.quality.name ~= data.target_quality then return false end
    elseif not M.marked(entity, player) then return false end
    if entity.name == 'deconstructible-tile-proxy' then
        local tile = entity.surface.get_tile(data.position)
        if data.old_tile and data.old_tile ~= tile.name then return false end
        if not player.mine_tile(tile) then return false end
        if entity.valid then entity.destroy() end
        return true
    end
    if not data.ground and requests.has_contents(entity) then return false end
    return player.mine_entity(entity)
end

local function pave(data)
    local surface = game.surfaces[data.surface_index]
    if not surface then return false end
    local old = surface.get_tile(data.position)
    if not old.collides_with('water_tile') or (data.old_tile and old.name ~= data.old_tile) then return false end
    local pos = old.position
    surface.set_tiles({{name='landfill', position=pos}}, true, 'abort_on_collision', true, false)
    if surface.get_tile(pos).name ~= 'landfill' then return false end
    return publish_tile(data, 'landfill', pos)
end

local handlers = {build=build, upgrade=upgrade, deconstruct=deconstruct, pave=pave}
local kinds = {['nano-build']='build', ['nano-upgrade']='upgrade', ['nano-deconstruct']='deconstruct', ['nano-pave']='pave'}

local function impact(event)
    local id = event.effect_id
    local kind = kinds[id]
    if not kind and id ~= 'nano-returners' and id ~= 'nano-constructor' and id ~= 'nano-leveler' then return end
    local source, pos, surface = event.source_entity, event.target_position, event.surface_index
    if not (source and source.valid and pos) then return end
    if kind then
        local data = flights.claim(source, pos, surface, kind)
        if not data then return end
        local ok, worked = pcall(handlers[kind], data)
        if not ok or not worked then refunds.refund(data, surface, data.position) end
        if not ok then events.report_error(worked) end
    elseif id == 'nano-returners' then
        local actor = flights.actor(source, surface)
        if actor then flights.shoot(actor.surface, 'nano-projectile-return', pos, actor, 0.3) end
    elseif source.type == 'character' and source.surface_index == surface then
        local player = source.player
        local fire = id == 'nano-constructor' and constructor_ammo_fired or leveler_ammo_fired
        if fire and player and player.valid and player.character == source then fire(player, pos) end
    end
end

events.on(defines.events.on_script_trigger_effect, impact)
return M
