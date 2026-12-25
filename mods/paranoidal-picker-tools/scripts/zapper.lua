-- Dropping a planner is destructive only while the player has opted into the zapper.
local events = require('utils/events')
local planners = {
    blueprint = true, ['blueprint-book'] = true, ['deconstruction-item'] = true,
    ['selection-tool'] = true, ['upgrade-item'] = true,
}

events.on(defines.events.on_player_dropped_item, function(event)
    local entity = event.entity
    if not (entity and entity.valid) then return end
    local stack = entity.stack
    if not (stack and stack.valid_for_read and planners[stack.type]) then return end
    local player = game.get_player(event.player_index)
    if not (player and player.mod_settings['picker-zapper'].value) then return end
    local surface, position = entity.surface, entity.position
    if entity.destroy() then surface.create_entity{name = 'drop-planner', position = position} end
end)
