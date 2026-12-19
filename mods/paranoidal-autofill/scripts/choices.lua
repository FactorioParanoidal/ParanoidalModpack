-- A snapshot lasts only for one refresh. Recipe enablement belongs to the
-- viewing force; the underlying prototype indices are shared by all players.
local compat = require('__paranoidal-autofill__/scripts/compat')
local M = {}

local function filter(names)
    if names[1] then return {{filter = 'name', name = names}} end
end

local function include(base, names, seen, extra)
    local extended
    for _, name in ipairs(extra) do
        if not seen[name] then
            if not extended then
                extended = {}
                for i, value in ipairs(names) do extended[i] = value end
            end
            extended[#extended + 1] = name
            seen[name] = true
        end
    end
    if extended then return filter(extended) end
    return base
end

function M.new(force, learned)
    local cache = {}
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
        local shown, seen = {}, {}
        for _, name in ipairs(info.items) do
            if cache[name] == nil then cache[name] = not learned or compat.item_learned(force, name) end
            if cache[name] then
                shown[#shown + 1] = name
                seen[name] = true
            end
        end
        local base = filter(shown)
        local selected = {}
        for i, item in ipairs(rule.items) do selected[i] = item.name end
        return include(base, shown, seen, selected), base
    end
    return {entities = entities, items = items}
end

return M
