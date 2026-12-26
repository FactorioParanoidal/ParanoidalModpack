-- Geometry and per-player selection for Even Pickier Dollies (MIT).
local util = require('util')
local const = require('scripts/dollies/constants')
local collision_masks = require('collision-mask-util')
local mod_data = assert(prototypes.mod_data['even-pickier-dollies']).data
local blacklist = mod_data.blacklist_names or {}
local tools = {}

function tools.flying_text(player, text, position, silent)
    player.create_local_flying_text {text = text, position = position}
    if not silent then player.play_sound {path = 'utility/cannot_build', position = player.position, volume = 1} end
end

function tools.allow_moving(entity, cheat_mode)
    local kind, name = entity.type, entity.name
    if const.blacklist_types[kind] or storage.blacklist_names[name] or blacklist[name] then return false end
    return cheat_mode or not const.whitelist_cheat_types[kind]
end

function tools.pdata(index)
    storage.dollies = storage.dollies or {}
    local data = storage.dollies[index]
    if not data then
        data = {}
        storage.dollies[index] = data
    end
    return data
end

function tools.save_entity(data, entity, tick)
    data.dolly = entity
    data.dolly_tick = entity and tick or nil
end

function tools.get_saved_entity(data, tick, seconds)
    local entity = data.dolly
    if not entity then return end
    if seconds > 0 and entity.valid and data.dolly_tick and tick <= data.dolly_tick + 60 * seconds then
        return entity
    end
    tools.save_entity(data, nil)
end

function tools.get_entity_to_move(player, data, tick, seconds)
    local saved = tools.get_saved_entity(data, tick, seconds)
    -- A remote-view or surface switch must not act on the old surface while
    -- collecting floor items and displaying errors on the new one.
    if saved and saved.surface_index ~= player.surface_index then
        tools.save_entity(data, nil)
        saved = nil
    end
    local selected = player.selected
    if not selected or (saved and not tools.allow_moving(selected, player.cheat_mode)) then return saved end
    return selected
end

function tools.can_wires_reach(entity)
    for _, connector in pairs(entity.get_wire_connectors(false) or {}) do
        for _, connection in pairs(connector.connections) do
            local other = connection.target
            if connection.origin == defines.wire_origin.player and other.owner.surface_index == entity.surface_index
                and not other.can_wire_reach(connector) then return false end
        end
    end
    return true
end

local ignored = {'item-entity', 'item-request-proxy', 'resource'}
function tools.has_collision(entity, area)
    local mask = entity.prototype.collision_mask
    -- This query only compares entities. Tile checks belong to the native move.
    if mask.colliding_with_tiles_only then return false end
    for _, other in pairs(entity.surface.find_entities_filtered {area = area, type = ignored, invert = true}) do
        if other ~= entity then
            local obstacle = other.prototype.collision_mask
            if not obstacle.colliding_with_tiles_only and collision_masks.masks_collide(mask, obstacle) then return true end
        end
    end
    return false
end

function tools.target(entity, direction, steps)
    local start, box = entity.position, entity.bounding_box
    if not direction then return start, box end
    local vector = util.direction_vectors[direction]
    local distance = steps * entity.prototype.build_grid_size
    local dx, dy = vector[1] * distance, vector[2] * distance
    local function shift(pos) return {x = pos.x + dx, y = pos.y + dy} end
    return shift(start), {left_top = shift(box.left_top), right_bottom = shift(box.right_bottom)}
end

-- Neighbours own the loader, beacon and drill links. A moved beacon also
-- changes receivers throughout its area, so retain the broad pass for it.
local owners = {'loader', 'loader-1x1', 'beacon', 'mining-drill', 'cliff'}
function tools.reconnect(entity, old_box)
    local box, radius = entity.bounding_box, const.grid_size
    local filter = {force = entity.force, area = {
        {math.min(old_box.left_top.x, box.left_top.x) - radius, math.min(old_box.left_top.y, box.left_top.y) - radius},
        {math.max(old_box.right_bottom.x, box.right_bottom.x) + radius, math.max(old_box.right_bottom.y, box.right_bottom.y) + radius},
    }}
    if entity.type ~= 'beacon' then filter.type = owners end
    entity.update_connections()
    for _, peer in pairs(entity.surface.find_entities_filtered(filter)) do
        if peer ~= entity then peer.update_connections() end
    end
end

return tools
