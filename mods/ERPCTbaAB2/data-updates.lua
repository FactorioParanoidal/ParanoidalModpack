require('prototypes.recipes.components')
local refits = require('prototypes.recipes.refits')
local private_list = require('__boblibrary__/private-list')

local recipes, items, technologies = data.raw.recipe, data.raw.item, data.raw.technology
local function unlock(technology, name, retired)
    local tech = technologies[technology]
    if not (tech and recipes[name]) then return end
    -- If replacing grants, build the private list as we check for an existing
    -- unlock. Keep authored rows in place, including duplicates and metadata.
    local effects = retired and {}
    local granted = false
    for _, effect in ipairs(tech.effects or {}) do
        local recipe = effect.type == 'unlock-recipe' and effect.recipe
        if recipe == name then
            if not retired then return end
            granted = true
        end
        if retired and not retired[recipe] then effects[#effects + 1] = effect end
    end
    effects = effects or private_list(tech.effects)
    if not granted then effects[#effects + 1] = {type = 'unlock-recipe', recipe = name} end
    tech.effects = effects
end

if refits.mining then
    -- Bonus cargo can be delivered directly on launch or by another refit.
    -- Retire each old unboxing independently, only for a displaced cargo.
    local retired = {['copper-dropship-unboxing'] = true, ['iron-dropship-unboxing'] = true}
    local function retain(products)
        for _, row in ipairs(products or {}) do
            local name = row.name or row[1]
            if name and (row.type or 'item') == 'item' then retired[name .. '-unboxing'] = nil end
        end
    end
    for _, kind in ipairs({'space', 'spy', 'mining', 'fabricator'}) do
        local id = kind .. '-shuttle'
        local payload, refit = items[id], recipes['refurbish-' .. id]
        if payload then retain(payload.rocket_launch_products) end
        if refit then retain(refit.results) end
    end
    unlock('asteroid-mining', 'random-dropship-unboxing', retired)
end

local machines = data.raw['assembling-machine']
if machines['advanced-assembler'] and data.raw['recipe-category']['satellite-crafting'] then
    machines['advanced-assembler'].crafting_categories = {'satellite-crafting'}
end
if machines['ground-auto-fabricator'] then machines['ground-auto-fabricator'].energy_usage = '1GW' end

local function delivery(name, material)
    local id = name .. '-delivery'
    if not (items[material] and recipes['iron-delivery'] and technologies['orbital-autonomous-fabricators'])
        or recipes[id] then return end
    local recipe = table.deepcopy(recipes['iron-delivery'])
    recipe.name = id
    recipe.localised_name = {'recipe-name.' .. id}
    recipe.icon, recipe.icons, recipe.icon_size = nil, nil, nil
    recipe.results = {{type = 'item', name = material, amount = 100}}
    if recipe.main_product then recipe.main_product = material end
    data:extend({recipe})
    unlock('orbital-autonomous-fabricators', id)
end

delivery('aluminium-plate', 'bob-aluminium-plate')
delivery('titanium-plate', 'bob-titanium-plate')
for i, material in ipairs({'aluminium-plate', 'copper', 'iron', 'steel', 'stone', 'titanium-plate', 'uranium'}) do
    local recipe = recipes[material .. '-delivery']
    if recipe then recipe.order = 'b' .. i end
end

local thorium = 'radioisotope-thermoelectric-generator-thorium'
local base = recipes['radioisotope-thermoelectric-generator']
if mods['paranoidal-clowns'] and base and not recipes[thorium] and items['bob-thorium-fuel-cell']
    and items['bob-insulated-cable'] and items['bob-titanium-plate'] and technologies['extremely-advanced-material-processing'] then
    local recipe = table.deepcopy(base)
    recipe.name = thorium
    recipe.localised_name = {'recipe-name.' .. thorium}
    recipe.ingredients = {
        {type = 'item', name = 'bob-thorium-fuel-cell', amount = 100},
        {type = 'item', name = 'bob-insulated-cable', amount = 500},
        {type = 'item', name = 'processing-unit', amount = 100},
        {type = 'item', name = 'bob-titanium-plate', amount = 100},
    }
    data:extend({recipe})
    unlock('extremely-advanced-material-processing', thorium)
end

local cannon = technologies['orbital-ion-cannon']
if mods['Kux-OrbitalIonCannon'] and cannon then
    local gps = technologies['robot-global-positioning-system-1']
    -- The Paranoidal late pass hides the complete GPS series. Keep the
    -- original rocket-silo gate there rather than linking to a hidden branch.
    if not mods.zzzparanoidal and gps and not gps.hidden and gps.enabled ~= false then
        bobmods.lib.tech.add_prerequisite('orbital-ion-cannon', gps.name)
        bobmods.lib.tech.remove_prerequisite('orbital-ion-cannon', 'rocket-silo')
    end
    local targeting = technologies['auto-targeting']
    local function price(technology, count)
        if not technology or not technology.unit or technology.unit.count_formula or technology.research_trigger then return end
        local unit = private_list(technology.unit)
        unit.count = count
        technology.unit = unit
    end
    price(targeting, 25000)
    price(cannon, 20000)
end
