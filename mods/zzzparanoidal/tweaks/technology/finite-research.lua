-- Complete, finite Beta 8 research definitions. A missing provider must not
-- leave half a new price/gate pair or turn a triggered research into a free one.
local M = {}
local technologies = data.raw.technology
local standard = {"automation-science-pack", "logistic-science-pack", "chemical-science-pack", "production-science-pack"}
function M.unit(count, time, packs)
    local ingredients = {}
    local numbered = type(packs) == "number"
    for i = 1, numbered and packs or #packs do
        local pack = numbered and standard[i] or packs[i]
        if type(pack) == "string" then ingredients[i] = {pack, 1}
        elseif type(pack) == "table" then ingredients[i] = {pack[1] or pack.name, pack[2] or pack.amount}
        else ingredients[i] = {} end -- incomplete bills are declined by available()
    end
    return {count = count, time = time, ingredients = ingredients}
end

function M.available(name, parents, unit)
    for _, parent in ipairs(parents or {}) do
        if parent == name or not technologies[parent] then return false end
    end
    if unit then
        if not (unit.ingredients and unit.ingredients[1] and type(unit.time) == "number" and unit.time > 0) then return false end
        if not unit.count_formula and not (type(unit.count) == "number" and unit.count > 0) then return false end
        local seen = {}
        for _, row in ipairs(unit.ingredients) do
            local id, amount = row[1] or row.name, row[2] or row.amount
            if not id or seen[id] or type(amount) ~= "number" or amount <= 0
                or not bobmods.lib.item.exists("item", id) then return false end
            seen[id] = true
        end
    end
    return true
end

function M.apply(name, parents, unit)
    local technology = technologies[name]
    if not technology or technology.max_level == "infinite" or not M.available(name, parents, unit) then return end
    if parents then technology.prerequisites = table.deepcopy(parents) end
    if unit then
        technology.unit = table.deepcopy(unit)
        technology.research_trigger = nil
    end
    return technology
end

function M.batch(prerequisites, units)
    local changed = {}
    for name, parents in pairs(prerequisites) do
        changed[name] = M.apply(name, parents, units and units[name])
    end
    for name, unit in pairs(units or {}) do
        if not prerequisites[name] then changed[name] = M.apply(name, nil, unit) end
    end
    return changed
end

-- A split uses the donor's presentation but none of its research mechanics.
-- Resolve new parents before registering children, regardless of table order.
function M.split(clones, definitions)
    local changed, visited = {}, {}
    local function install(name)
        if visited[name] then return changed[name] end
        visited[name] = true
        local spec, donor = definitions[name], clones[name]
        local parents = spec[4]
        for _, parent in ipairs(parents) do
            if definitions[parent] then
                -- An existing ID is not a successful installation of this split.
                -- Follow its requested definition as well, including cycle stops.
                if not install(parent) then return end
            elseif not technologies[parent] then return end
        end
        local unit = M.unit(spec[1], spec[2], spec[3])
        if technologies[name] then
            changed[name] = M.apply(name, parents, unit)
        elseif donor and technologies[donor[1]] and M.available(name, parents, unit) then
            local source = technologies[donor[1]]
            local new = {type = "technology", name = name, localised_name = donor[2], order = source.order,
                effects = {}, prerequisites = table.deepcopy(parents), unit = unit}
            if donor[3] then new.icon, new.icon_size = donor[3], 256
            elseif source.icons then new.icons = table.deepcopy(source.icons); new.icon_size = source.icon_size
            else new.icon, new.icon_size = source.icon, source.icon_size end
            data:extend({new})
            changed[name] = new
        end
        return changed[name]
    end
    for name in pairs(definitions) do install(name) end
    return changed
end

-- Keep an optional provider's remaining grant or live prerequisite usable.
-- A research-evolution tooltip is not a gameplay effect. The saved ID stays.
function M.vacant(technology)
    if not technology or technology.research_trigger or technology.max_level == "infinite" then return false end
    for _, effect in ipairs(technology.effects or {}) do
        local description = effect.type == "nothing" and effect.effect_description
        local key = type(description) == "table" and description[1]
        if key ~= "research-evolution-factor-effect" and key ~= "research-evolution-factor-effect-range"
            and key ~= "research-evolution-factor-effect-unknown" then return false end
    end
    return true
end
function M.retire(names)
    local candidates = {}
    for _, name in ipairs(names) do
        if M.vacant(technologies[name]) then candidates[name] = technologies[name] end
    end
    if not next(candidates) then return end
    for _, technology in pairs(technologies) do
        if not technology.hidden and technology.enabled ~= false then
            for _, parent in ipairs(technology.prerequisites or {}) do candidates[parent] = nil end
        end
    end
    for _, technology in pairs(candidates) do technology.hidden, technology.enabled = true, false end
end
return M
