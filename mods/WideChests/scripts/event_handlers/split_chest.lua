local Shapes = require('scripts.shapes')
local Replace = require('scripts.replacement')

local function split(event)
    if event.item ~= MergingChests.merge_selection_tool_name then return end
    local player = game.get_player(event.player_index)
    if not MergingChests.can_use_tool(player) then return end
    local force = player.force
    for _, entity in ipairs(event.entities) do
        -- A subscriber to the preceding split may have removed the next entity.
        if not (MergingChests.can_use_tool(player) and event.surface.valid and force.valid and player.force == force) then return end
        if entity.valid and entity.surface == event.surface and entity.force == force then
            local ghost = entity.name == 'entity-ghost'
            local shape = Shapes.get(ghost and entity.ghost_name or entity.name)
            if shape and Replace.run(player, event.surface, {entity}, shape, entity.position, ghost, true) == false then return end
        end
    end
end

script.on_event(defines.events.on_player_alt_selected_area, split)
