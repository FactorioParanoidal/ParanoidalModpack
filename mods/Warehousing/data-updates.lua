-- Keep the existing steel-chest gate for surface restrictions. Do not silently drop
-- additional properties, tighter bounds or a building's own placement conditions.
local steel = data.raw.container['steel-chest']
if not (steel and steel.surface_conditions) then return end
local catalogue = require('prototypes.catalogue')

-- Buildings without their own bounds share the calculation, not the result
-- tables. Conflicts still need to be reported separately for each name.
local inherited
local function constrain(prototype)
    if not prototype then return end
    local own = prototype.surface_conditions
    if not own and inherited then
        prototype.surface_conditions = table.deepcopy(inherited)
        return
    end
    local result, bounds = {}, {}
    local function add(rule)
        local existing = bounds[rule.property]
        if not existing then
            existing = table.deepcopy(rule)
            result[#result + 1] = existing
            bounds[rule.property] = existing
        else
            if rule.min then existing.min = math.max(existing.min or rule.min, rule.min) end
            if rule.max then existing.max = math.min(existing.max or rule.max, rule.max) end
        end
        return not (existing.min and existing.max and existing.min > existing.max)
    end
    if own then
        for _, rule in ipairs(own) do if not add(rule) then return end end
    end
    for _, rule in ipairs(steel.surface_conditions) do
        if not add(rule) then
            log('Warehousing: conflicting ' .. rule.property .. ' bounds for ' .. prototype.name .. '; retaining existing conditions')
            return
        end
    end
    local properties = data.raw['surface-property']
    if properties and properties.gravity and not add{property = 'gravity', min = 0.1} then
        log('Warehousing: gravity conflict for ' .. prototype.name .. '; retaining existing conditions')
        return
    end
    if not own then inherited = result end
    prototype.surface_conditions = result
end

for _, family in ipairs(catalogue.families) do
    for _, mode in ipairs(catalogue.modes) do
        local kind = mode.tier == 0 and 'container' or 'logistic-container'
        constrain(data.raw[kind][family.name .. '-' .. mode.name])
    end
end
