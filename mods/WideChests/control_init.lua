--- @alias chest_merged_event { player_index: number, surface: LuaSurface, split_chests: LuaEntity[], merged_chest: LuaEntity, is_ghost: boolean }

function MergingChests.get_minimum_quality(entities)
    local minimum, rank
    for _, entity in ipairs(entities) do
        local quality = entity.quality
        -- Defects and normal share level zero; preserve the pack's defect ordering.
        local defect = quality.name:match('^ic%-defect%-([1-5])$')
        local value = defect and -tonumber(defect) or quality.level
        if not minimum or value < rank then minimum, rank = quality, value end
    end
    return minimum or prototypes.quality.normal
end

function MergingChests.can_use_tool(player)
    if not (player and player.valid) or player.controller_type == defines.controllers.spectator then return false end
    local group = player.permission_group or game.permissions.get_group(0)
    return group and (group.allows_action(defines.input_action.select_area)
        and group.allows_action(defines.input_action.build)
        and group.allows_action(defines.input_action.deconstruct))
end

function MergingChests.notify(player, key, position, surface)
    if player and player.valid then
        local text = {'flying-text.' .. MergingChests.prefix_with_modname(key)}
        if position and surface and surface.valid and (player.surface ~= surface or key == 'excess-retained' or key == 'recovery-needed') then
            player.print({'', text, ' [gps=', position.x, ',', position.y, ',', surface.name, ']'})
        elseif position and (not surface or player.surface == surface) then player.create_local_flying_text{text = text, position = position}
        else player.print(text) end
    end
end

-- Keep event allocation order, remote interface and payload names stable for subscribers.
MergingChests.on_chest_merged_event_name = script.generate_event_name()
MergingChests.on_chest_split_event_name = script.generate_event_name()
remote.add_interface('MergingChests', {
    get_chest_merged_event_name = function() return MergingChests.on_chest_merged_event_name end,
    get_chest_split_event_name = function() return MergingChests.on_chest_split_event_name end
})
