local sites = require('sites')
local catalog = require('prototypes.catalog')
local raw = data.raw

-- A recipe with the expected name need not still build our first stage.
-- Leave the original unlock alone when another integration retired the kit.
local function supplies_site(variant, recipe)
    local item = raw.item[variant.kit]
    if not (recipe and not recipe.hidden and item and not item.hidden and item.place_result == variant.machines[1]
        and raw['assembling-machine'][item.place_result]) then return false end
    for _, row in ipairs(recipe.results or {}) do
        if (row.type or 'item') == 'item' and (row.name or row[1]) == variant.kit
            and (row.amount or row[2] or row.amount_min or 0) > 0
            and (row.independent_probability or 1) == 1 and not row.shared_probability then return true end
    end
    return false
end

local function redirect_unlock(variant)
    local technology = raw.technology[variant.technology]
    local original, kit = raw.recipe[variant.final], raw.recipe[variant.recipe]
    if not (technology and not technology.hidden and technology.enabled ~= false
        and original and supplies_site(variant, kit)) then return end
    local effects, existing, unlocked = {}, nil, nil
    for _, effect in ipairs(technology.effects or {}) do
        if effect.type == 'unlock-recipe' and (effect.recipe == variant.final or effect.recipe == variant.recipe) then
            if not unlocked then unlocked = #effects + 1; effects[unlocked] = effect end
            if effect.recipe == variant.recipe and not existing then existing = effect end
        else
            effects[#effects + 1] = effect
        end
    end
    -- Retain the kit's metadata without renaming a sibling technology's
    -- shared effect. A third party may have moved the unlock elsewhere.
    if unlocked then
        local grant = table.deepcopy(existing or effects[unlocked])
        grant.recipe, effects[unlocked] = variant.recipe, grant
        technology.effects, original.hidden = effects, true
    end
end

for _, variant in ipairs(catalog) do
    local item, kit = raw.item[variant.final], raw.item[variant.kit]
    if item and kit and item.subgroup then kit.subgroup = item.subgroup end
    local target = raw[variant.class] and raw[variant.class][variant.final]
    if mods['space-exploration'] and target then
        for _, name in ipairs(variant.machines) do
            local stage = raw['assembling-machine'][name]
            if stage then stage.collision_mask = target.collision_mask and table.deepcopy(target.collision_mask) or nil end
        end
    end
    redirect_unlock(variant)
end

if not (mods['space-exploration'] and raw.item['se-heat-shielding'] and raw.item['rocket-control-unit']) then return end
local cost = settings.startup['rsc-st-cost-mp'].value
local final = raw.recipe[sites.main.recipes[6]]
local function remove_processor(recipe)
    if not recipe then return end
    local kept = {}
    for _, ingredient in ipairs(recipe.ingredients or {}) do
        if (ingredient.name or ingredient[1]) ~= 'processing-unit' or ingredient.type == 'fluid' then
            kept[#kept + 1] = ingredient
        end
    end
    recipe.ingredients = kept
end
local function include(name, amount)
    for _, ingredient in ipairs(final.ingredients) do
        if (ingredient.name or ingredient[1]) == name and ingredient.type ~= 'fluid' then return end
    end
    final.ingredients[#final.ingredients + 1] = {type = 'item', name = name, amount = math.ceil(amount * cost)}
end
if final then
    remove_processor(final)
    remove_processor(raw.recipe[sites.main.recipe])
    remove_processor(raw.recipe[sites.cargo.recipe])
    include('se-heat-shielding', 10)
    include('rocket-control-unit', 5)
end
