-- Recipe and technology edits, the same results the stdlib2 Recipe/Technology helpers gave.
local function replace_ingredient(recipe_name, old, new)
    local recipe = data.raw.recipe[recipe_name]
    if not (recipe and data.raw.item[new]) then return end
    for i, ingredient in ipairs(recipe.ingredients or {}) do
        if (ingredient.type or 'item') == 'item' and (ingredient.name or ingredient[1]) == old then
            local replacement = table.deepcopy(ingredient)
            if ingredient.name then replacement.name = new else replacement[1] = new end
            recipe.ingredients[i] = replacement
        end
    end
end

local function add_ingredient(recipe_name, name)
    local recipe = data.raw.recipe[recipe_name]
    if not (recipe and data.raw.item[name]) then return end
    recipe.ingredients = recipe.ingredients or {}
    for _, ingredient in ipairs(recipe.ingredients) do
        if (ingredient.type or 'item') == 'item' and (ingredient.name or ingredient[1]) == name then return end
    end
    recipe.ingredients[#recipe.ingredients + 1] = {type = 'item', name = name, amount = 1}
end

require('prototypes/technology/shortcuts')

-- Modular roboports belong to Logistics, independently of Electronics.
local modular = settings.startup['bobmods-logistics-disableroboports']
if mods.boblogistics and modular and modular.value then
    replace_ingredient('roboport-interface', 'roboport', 'bob-logistic-zone-expander')
end

if mods['bobelectronics'] then
    replace_ingredient('gun-nano-emitter', 'electronic-circuit', 'bob-basic-circuit-board')
    replace_ingredient('ammo-nano-constructors', 'electronic-circuit', 'bob-basic-circuit-board')
    replace_ingredient('ammo-nano-levelers', 'electronic-circuit', 'bob-basic-circuit-board')

    add_ingredient('equipment-bot-chip-items', 'bob-robot-brain')
    add_ingredient('equipment-bot-chip-trees', 'bob-robot-brain')
    add_ingredient('equipment-bot-chip-nanointerface', 'bob-robot-brain')
    add_ingredient('equipment-bot-chip-launcher', 'bob-robot-brain')
    add_ingredient('equipment-bot-chip-feeder', 'bob-robot-brain')
end

if mods['aai-industry'] then
    local tech = data.raw.technology['nanobots']
    if tech then
        local pre = tech.prerequisites or {}
        if data.raw.technology['electronics'] then
            for i = #pre, 1, -1 do
                if pre[i] == 'logistics' then table.remove(pre, i) end
            end
            local found = false
            for _, name in pairs(pre) do
                if name == 'electronics' then found = true end
            end
            if not found then pre[#pre + 1] = 'electronics' end
        end
        tech.prerequisites = #pre > 0 and pre or nil
    end
    --removing logistics is debatable, but most people would have it by that point anyway, 
    --and it's a pretty arbitrary prereq in the first place
end

local network_chip = data.raw.recipe['equipment-bot-chip-nanointerface']
if network_chip and not settings.startup['nanobots-auto'].value then network_chip.hidden = true end
