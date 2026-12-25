-- Shared by the shortcut, its key binding and the Picker planner menu.
-- Keep the existing priority and 255-entry policy. Index each category lazily;
-- prototypes are immutable for the lifetime of this Lua state.
local categories = {
    {'item', 'item-entity'}, {'cliff', 'cliff'}, {'fish', 'fish'},
    {'rocks', 'simple-entity'}, {'trees', 'tree'},
}
local LIMIT = 255
local cache = {}

local function candidates(kind)
    if cache[kind] then return cache[kind] end
    local names = {}
    for name, prototype in pairs(prototypes.get_entity_filtered{{filter = 'type', type = kind}}) do
        if not prototype.has_flag('not-deconstructable') and (kind == 'cliff' or prototype.mineable_properties.minable)
            and (kind ~= 'simple-entity' or prototype.count_as_rock_for_filtered_deconstruction
                or name:sub(1, 14) == 'fulgoran-ruin-') then
            names[#names + 1] = name
            if #names > LIMIT then break end
        end
    end
    cache[kind] = names
    return names
end

local function selection(player)
    local options = settings.get_player_settings(player)
    local types = {}
    for _, spec in ipairs(categories) do
        if options['environment-killer-' .. spec[1]].value then types[#types + 1] = spec[2] end
    end
    if #types == 2 and types[1] == 'simple-entity' and types[2] == 'tree' then return true end
    local filters = {}
    for _, kind in ipairs(types) do
        for _, name in ipairs(candidates(kind)) do
            if #filters == LIMIT then return filters, true end
            filters[#filters + 1] = name
        end
    end
    if #filters > 0 then return filters end
end

return function(player)
    if not (player and player.valid and prototypes.item['tree-killer'] and player.cursor_stack) then return false end
    local filters, overflow = selection(player)
    if not filters then
        -- An empty filter list would make this an unrestricted deconstruction planner.
        player.print({'Shortcuts-ick.environment-empty'})
        return false
    end
    if not player.clear_cursor() then return false end
    local cursor = player.cursor_stack
    if not (cursor and cursor.valid and not cursor.valid_for_read and not player.cursor_record
        and cursor.set_stack{name = 'tree-killer'} and cursor.valid_for_read
        and cursor.name == 'tree-killer' and cursor.is_deconstruction_item) then return false end
    if filters == true then
        cursor.trees_and_rocks_only = true
    else
        cursor.entity_filters = filters
        if not next(cursor.entity_filters or {}) then
            cursor.clear()
            player.print({'Shortcuts-ick.environment-empty'})
            return false
        end
    end
    if overflow then player.print({'Shortcuts-ick.environment-limit', LIMIT}) end
    return true
end
