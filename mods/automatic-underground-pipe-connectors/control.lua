local util = require("util")
local lookup = require("lib.lookup")
local neighbors = require("lib.neighbors")
local placement = require("lib.placement")
local stock = require("lib.stock")

script.on_init(lookup.rebuild)
script.on_configuration_changed(lookup.rebuild)

local function on_built_entity(event)
    local entity = event.entity
    if not (entity and entity.valid) then return end
    local planned = entity.type == "entity-ghost"
    local name = planned and entity.ghost_name or entity.name
    local entry = storage.pipe_lookup and storage.pipe_lookup[name]
    if not entry then return end
    local direction = entity.direction
    local directions = neighbors.directions_to_neighbors[direction]
    local step = util.direction_vectors[direction]
    if not (directions and step) then return end
    local player = game.get_player(event.player_index)
    if not (player and player.valid) then return end
    local force = entity.force
    if player.force ~= force then return end
    local origin = entity.position
    local position = {origin.x + step[1], origin.y + step[2]}
    local found, ghost = neighbors.find_connection_neighbor(entity.surface, origin, directions, name, position, force)
    if not found then return end
    stock.flush(player)
    placement.connect(player, entity, position, entry, planned or ghost)
end

script.on_event(defines.events.on_built_entity, on_built_entity,
    {{filter = "type", type = "pipe-to-ground"}, {filter = "ghost_type", type = "pipe-to-ground"}})
script.on_event(defines.events.on_player_joined_game, function(event)
    local player = game.get_player(event.player_index)
    if player then stock.flush(player) end
end)
script.on_event(defines.events.on_pre_player_removed, function(event)
    local player = game.get_player(event.player_index)
    local pending = storage.pending_refunds
    if not (player and pending and pending[player.index]) then return end
    stock.flush(player)
    if pending[player.index] then
        -- Removed prototypes can make legacy refunds undeliverable. Do not hand
        -- these to a different player if Factorio reuses the index later.
        storage.unclaimed_refunds = storage.unclaimed_refunds or {}
        table.insert(storage.unclaimed_refunds, {owner = player.name, items = pending[player.index]})
        pending[player.index] = nil
    end
end)
