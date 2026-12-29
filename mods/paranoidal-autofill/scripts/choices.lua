-- A snapshot lasts only for one refresh. Recipe enablement belongs to the
-- viewing force; the underlying prototype indices are shared by all players.
local compat = require('__paranoidal-autofill__/scripts/compat')
local M = {}

local function filter(names)
    if names[1] then return {{filter = 'name', name = names}} end
end

-- A previously selected item belongs only to its row, not to the shared
-- filter or to the empty slot used for adding another item.
local function include(options, items)
    local extended, added
    for _, item in ipairs(items) do
        local name = item.name
        if not options.seen[name] and not (added and added[name]) then
            if not extended then
                extended, added = {}, {}
                for i, value in ipairs(options.names) do extended[i] = value end
            end
            extended[#extended + 1] = name
            added[name] = true
        end
    end
    if extended then return filter(extended) end
    return options.base
end

function M.new(force, learned)
    local cache, filters = {}, {}
    local names, known, entity_filter
    local function entities(current)
        if not names then
            names, known = {}, {}
            for _, name in ipairs(compat.get().entity_names) do
                if not learned or compat.entity_learned(force, name) then
                    names[#names + 1] = name
                    known[name] = true
                end
            end
            entity_filter = filter(names)
        end
        if not current or known[current] then return entity_filter end
        -- An old selection not currently learned is local to this one row.
        local extended = {}
        for i, name in ipairs(names) do extended[i] = name end
        extended[#extended + 1] = current
        return filter(extended)
    end
    local function items(rule)
        local info = compat.entity(rule.entity)
        if not info then return end
        local options = filters[info.items]
        if not options then
            local shown, seen = info.items, info.item_set
            if learned then
                shown, seen = {}, {}
                for _, name in ipairs(info.items) do
                    if cache[name] == nil then cache[name] = compat.item_learned(force, name) end
                    if cache[name] then
                        shown[#shown + 1] = name
                        seen[name] = true
                    end
                end
            end
            options = {names = shown, seen = seen, base = filter(shown)}
            filters[info.items] = options
        end
        return include(options, rule.items), options.base
    end
    return {entities = entities, items = items}
end

return M
