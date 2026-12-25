local debug_chat = require('__mferrari_lib__/paranoidal-debug-chat')

-- Keep the blueprint off the ground. Its stack is needed only for import
-- and ghost creation, never while reviving the resulting entities.
local function build(stack, blueprint, surface, center, force, direction, check_terrain)
    if stack.import_stack(blueprint) ~= 0 or not stack.valid_for_read or not stack.is_blueprint or not stack.is_blueprint_setup() then
        return nil
    end
    local args = {surface = surface, position = center, force = force, direction = direction,
        build_mode = defines.build_mode.superforced, skip_fog_of_war = false}
    local ghosts = stack.build_blueprint(args)
    if check_terrain and prototypes.tile.landfill then
        local land = {}
        for _, ghost in ipairs(ghosts) do
            if ghost.valid and ghost.type == 'tile-ghost' and surface.get_tile(ghost.position).collides_with('water_tile') then
                land[#land + 1] = {name = 'landfill', position = ghost.position}
            end
        end
        if #land > 0 then
            for _, ghost in ipairs(ghosts) do if ghost.valid then ghost.destroy() end end
            surface.set_tiles(land)
            ghosts = stack.build_blueprint(args)
        end
    end
    return ghosts
end

-- Rolling stock needs its complete track, not just ground-level straight rails.
local rails = {
    ['straight-rail'] = true, ['half-diagonal-rail'] = true, ['curved-rail-a'] = true, ['curved-rail-b'] = true,
    ['legacy-straight-rail'] = true, ['legacy-curved-rail'] = true, ['elevated-straight-rail'] = true,
    ['elevated-half-diagonal-rail'] = true, ['elevated-curved-rail-a'] = true, ['elevated-curved-rail-b'] = true,
}
local function construction_stage(ghost)
    if ghost.type == 'tile-ghost' then return 1 end
    if ghost.type ~= 'entity-ghost' then return 4 end
    local kind = ghost.ghost_type
    if kind == 'rail-support' or kind == 'rail-ramp' then return 2 end
    if rails[kind] then return 3 end
    return 4
end

local function tile_policy(ghost, options, surface)
    if not options or ghost.type ~= 'tile-ghost' then return end
    local name = ghost.ghost_name
    local chance = options.holes
    if type(chance) == 'table' then chance = chance[name] end
    if (chance and math.random() < chance) or (options.remove_tiles and in_list(options.remove_tiles, name)) then
        ghost.destroy()
        return
    end
    local replacement = options.replace_tiles and options.replace_tiles[name]
    if replacement and prototypes.tile[replacement] then
        local pos = ghost.position
        ghost.destroy()
        surface.set_tiles{{name = replacement, position = pos}}
    end
end

local function substitute(entity, name)
    if not name or name == entity.name or not prototypes.entity[name] then return end
    local surface = entity.surface
    local args = {name = name, position = entity.position, force = entity.force, direction = entity.direction}
    local group = entity.prototype.fast_replaceable_group
    args.fast_replace = group ~= nil and group == prototypes.entity[name].fast_replaceable_group and surface.can_fast_replace(args)
    args.quality = entity.quality.name
    args.preserve_ghosts_and_corpses = true
    local replacement = surface.create_entity(args)
    if not (replacement and replacement.valid) then return end
    if entity.valid and not entity.destroy() then replacement.destroy(); return end
    return replacement
end

local function apply_entity(entity, options, replaced, others)
    local replacement = options and options.replace_entities and substitute(entity, options.replace_entities[entity.name])
    if replacement then entity = replacement; replaced[#replaced + 1] = entity
    elseif entity.valid then others[#others + 1] = entity
    else return end
    if not options then return end
    if options.non_minable_all or (options.non_minables and options.non_minables[entity.name]) then entity.minable_flag = false end
    if options.indestructible_all or (options.indestructibles and options.indestructibles[entity.name]) then entity.destructible = false end
end

function mf_build_blueprint(blueprint, surface, center, force, direction, about_tiles, about_entity, quiet, check_terrain)
    local temp = game.create_inventory(1)
    local ok, ghosts = pcall(build, temp[1], blueprint, surface, center, force, direction, check_terrain)
    temp.destroy()
    if not ok then error(ghosts, 0) end
    if not ghosts then
        if not quiet then debug_chat.print('Ошибка библиотеки событий: не удалось загрузить строку чертежа') end
        return
    end
    if #ghosts == 0 then
        if not quiet then debug_chat.print('Ошибка библиотеки событий: в чертеже нет призраков для постройки') end
        return {}, {}
    end
    local replaced, others, stages = {}, {}, {{}, {}, {}, {}}
    for _, ghost in ipairs(ghosts) do
        if ghost.valid then
            local target = stages[construction_stage(ghost)]
            target[#target + 1] = ghost
        end
    end
    local overflow = game.create_inventory(1)
    local last_position = center
    local function release_items()
        if overflow.is_empty() then return end
        for i = 1, #overflow do
            local stack = overflow[i]
            if stack.valid_for_read then
                surface.spill_item_stack{position = last_position, stack = stack, allow_belts = false,
                    drop_full_stack = true, use_start_position_on_failure = true}
                stack.clear()
            end
        end
    end
    local function revive(ghost)
        if not ghost.valid then return end
        tile_policy(ghost, about_tiles, surface)
        if not ghost.valid then return end
        last_position = ghost.position
        local result, entity = ghost.revive{overflow = overflow}
        release_items()
        if result == nil then
            -- Do not destroy all unrelated entities in a blocked bounding box.
            if not quiet then debug_chat.print('Ошибка библиотеки событий: не удалось восстановить призрак чертежа') end
            return
        end
        if entity and entity.valid then apply_entity(entity, about_entity, replaced, others) end
    end
    local function construct()
        for stage, batch in ipairs(stages) do
            if stage == 3 then
                for i = #batch, 1, -1 do revive(batch[i]) end
            else
                for i = 1, #batch do revive(batch[i]) end
            end
        end
    end
    local built, reason = pcall(construct)
    -- Do not retry a failed construction or spill. Release the script inventory
    -- even when a caller-supplied replacement fails and the caller catches it.
    overflow.destroy()
    if not built then error(reason, 0) end
    return replaced, others
end
