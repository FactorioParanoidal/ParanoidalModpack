local sites = require('sites')
local catalog = require('prototypes.catalog')
local cost = settings.startup['rsc-st-cost-mp'].value
local raw = data.raw

local function first_item(...)
    for i = 1, select('#', ...) do
        local name = select(i, ...)
        if raw.item[name] then return name end
    end
    error('Rocket-Silo-Construction: no ingredient available: ' .. table.concat({...}, ', '))
end

local function part(name, amount)
    return {type = 'item', name = name, amount = math.ceil(amount * cost)}
end

-- Only the original kit ingredients are quartered. The drills are a fixed cost.
local area = settings.startup['bobmods-mining-areadrills']
local drill = mods.SeaBlock and raw.item['thermal-extractor'] and 'thermal-extractor'
    or (not area or area.value) and raw.item['bob-area-mining-drill-3'] and 'bob-area-mining-drill-3'
    or first_item('electric-mining-drill')
local function excavation_kit(variant)
    local source = raw.recipe[variant.final]
    local ingredients = {}
    -- Quarter only the donor price, not the extra excavation equipment. A
    -- positional ingredient and a named one must produce the same kit bill.
    for i, original in ipairs(source.ingredients) do
        local row = table.deepcopy(original)
        row.name, row.type = row.name or row[1], row.type or 'item'
        row.amount = math.ceil((row.amount or row[2]) / 4)
        row[1], row[2] = nil, nil
        if row.ignored_by_stats then row.ignored_by_stats = math.ceil(row.ignored_by_stats / 4) end
        ingredients[i] = row
    end
    local function include(extra)
        for _, row in ipairs(ingredients) do
            if row.type == 'item' and row.name == extra.name then
                row.amount = row.amount + extra.amount
                return
            end
        end
        ingredients[#ingredients + 1] = extra
    end
    if variant ~= sites.probe then include({type = 'item', name = drill, amount = 100}) end
    if variant == sites.main and raw.item['advanced-processing-unit'] then
        include(part('advanced-processing-unit', 10))
    end
    local energy = 100
    if variant == sites.probe then energy = source.energy_required end
    return {
        type = 'recipe', name = variant.recipe, icons = catalog.icons(variant),
        order = variant == sites.main and 'r-s' or 'e-g', enabled = false,
        energy_required = energy, ingredients = ingredients,
        results = {{type = 'item', name = variant.kit, amount = 1}},
    }
end

local sand = first_item('sand', 'solid-sand', 'stone')
local slag = first_item('slag', 'ei_slag', 'stone')
local function results(stage)
    -- Hidden, zero-chance stage markers are still referenced by save prototypes.
    local list = {{type = 'item', name = 'rsc-building-stage' .. stage, amount = 1, independent_probability = 0}}
    local function add(name, amount, chance)
        if raw.item[name] then
            list[#list + 1] = {type = 'item', name = name, amount = amount, independent_probability = chance}
        end
    end
    if sites.excavation(stage) then
        if sand == 'stone' then
            add('stone', 50)
            if stage == 3 then
                add('coal', 5, 0.15)
                add('iron-ore', 5, 0.15)
                add('copper-ore', 5, 0.15)
            end
        else
            add('stone', 20, stage == 1 and 0.15 or 0.10)
            add(sand, 100)
        end
        add('stone-crushed', stage == 1 and 10 or 15)
        if slag ~= 'stone' then add(slag, stage == 1 and 40 or 60) end
        if stage == 3 then
            for i = 1, 6 do add('angels-ore' .. i, 2) end
        end
    elseif stage == 2 or stage == 4 then
        add(slag, 40, 0.25)
    end
    return list
end

local brick = first_item('concrete-brick', 'stone-brick')
local brick2 = first_item('reinforced-concrete-brick', 'stone-brick')
local stick = first_item('ei_iron-beam', 'chromium-rod', 'titanium-plate', 'iron-stick')
local stick2 = first_item('ei_steel-mechanical-parts', 'chromium-piston', stick)
local steel = first_item('steel-beam', 'cobalt-steel-alloy', 'steel-plate')
local copper = first_item('ei_lead-plate', 'chromium-plate-heavy', 'angels-wire-coil-copper', 'copper-plate')
local cable = first_item('ei_insulated-wire', 'copper-cable-heavy', 'gilded-copper-cable', 'copper-cable')
local concrete_fluid = mods.IndustrialRevolution3 and raw.fluid['concrete-fluid'] and 'concrete-fluid' or 'water'
local inputs = {
    [1] = {},
    [2] = {
        part('concrete', 50), part(brick, 10), part(steel, steel == 'steel-plate' and 20 or 5),
        part(stick, stick == 'iron-stick' and 30 or 5),
        {type = 'fluid', name = concrete_fluid, amount = math.ceil(500 * cost)},
    },
    [3] = {},
    [4] = {
        part('concrete', 50), part(brick, 10), part(steel, steel == 'steel-plate' and 20 or 10),
        part(stick2, stick == 'iron-stick' and 30 or 15), part('pipe', 20), part('pipe-to-ground', 10),
    },
    [5] = {
        part(brick2, 10), part(cable, 100), part('electronic-circuit', 20), part(copper, 40), part(steel, 10),
    },
    [6] = {
        part('refined-concrete', 10), part('electric-engine-unit', 5),
        part(first_item('computer-mk3', 'processing-unit'), 5),
        part(first_item('computer-mk2', 'advanced-circuit'), 10),
        part(first_item('computer-mk1', 'electronic-circuit'), 30), part('radar', 2),
    },
}
if mods['Warp-Drive-Machine'] and raw.item['warponium-plate'] then
    table.insert(inputs[5], part('warponium-plate', 10))
end
if mods.IndustrialRevolution3 and raw.item['gold-cable'] then table.insert(inputs[5], part('gold-cable', 20)) end
if raw.item['advanced-processing-unit'] then table.insert(inputs[6], part('advanced-processing-unit', 5)) end

local function probe_inputs(stage)
    if stage == 5 then
        return {part('electronic-circuit', 20), part('se-holmium-cable', 10), part('se-heat-shielding', 10),
            part('se-heavy-girder', 5), part('se-aeroframe-pole', 10)}
    end
    return {part('processing-unit', 10), part('electric-engine-unit', 10), part('se-heat-shielding', 10),
        part('se-holmium-cable', 10), part('se-heavy-girder', 5), part('se-aeroframe-scaffold', 5)}
end

local function stage_recipe(stage, variant)
    return {
        type = 'recipe', name = variant.recipes[stage],
        icon = '__Rocket-Silo-Construction__/graphics/icon/stage' .. stage .. '.png', icon_size = 64,
        order = 'rsc-stage' .. stage, categories = {'rsc-stage' .. stage},
        subgroup = stage == 2 and 'fluid-recipes' or 'defensive-structure',
        enabled = true, hidden = true, hide_from_stats = true, hidden_from_player_crafting = true,
        always_show_made_in = false, main_product = stage == 2 and '' or nil,
        energy_required = sites.excavation(stage) and 1 or 5, raise_on_crafted = true,
        ingredients = variant == sites.probe and probe_inputs(stage) or inputs[stage], results = results(stage),
    }
end

local recipes = {}
for _, variant in ipairs(catalog) do
    recipes[#recipes + 1] = excavation_kit(variant)
    for stage = 1, 6 do
        if variant == sites.main or variant.recipes[stage] ~= sites.main.recipes[stage] then
            recipes[#recipes + 1] = stage_recipe(stage, variant)
        end
    end
end
data:extend(recipes)
