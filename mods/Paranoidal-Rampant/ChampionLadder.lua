-- Vanilla/Bob nests use distinct health levels, not the Rampant tier suffix.
-- Shared by data-final-fixes and both AIs. A tie goes to the first definition
-- in the nest, while a unit already at the top keeps its own name.
local M = {}

function M.kind(name)
    if name:find("flyer", 1, true) then return "flyer" end
    if name:find("spitter", 1, true) then return "spitter" end
    return "biter"
end

function M.build(definitions, units, health_of)
    local names, groups, stronger = {}, {}, {}
    for _, definition in pairs(definitions) do
        local name = definition.unit or definition[1]
        local unit = name and units[name]
        if unit then
            names[#names + 1] = name
            local kind, health = M.kind(name), health_of(unit)
            local group = groups[kind]
            if not group then
                group = {levels = {}, first = {}}
                groups[kind] = group
            end
            if not group.first[health] then
                group.first[health] = name
                group.levels[#group.levels + 1] = health
            end
            stronger[name] = health
        end
    end
    for _, group in pairs(groups) do
        local levels = group.levels
        table.sort(levels)
        for i, health in ipairs(levels) do group.first[health] = group.first[levels[i + 1]] end
    end
    for name, health in pairs(stronger) do
        stronger[name] = groups[M.kind(name)].first[health]
    end
    return stronger, names
end

function M.climb(stronger, name, steps)
    for _ = 1, steps do
        if not stronger[name] then break end
        name = stronger[name]
    end
    return name
end

-- A control stage sees immutable spawn lists and normal-quality health.
-- Keep only successor names; a load/config change recreates the closure.
function M.runtime()
    local by_nest = {}
    local function health_of(unit) return unit.get_max_health() end
    return function(nest, definitions, units, name, steps)
        local stronger = by_nest[nest]
        if not stronger then
            stronger = M.build(definitions, units, health_of)
            by_nest[nest] = stronger
        end
        return M.climb(stronger, name, steps)
    end
end

return M
