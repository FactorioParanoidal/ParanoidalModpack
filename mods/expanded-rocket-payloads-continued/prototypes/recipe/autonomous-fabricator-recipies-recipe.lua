local util = require('prototypes.modutils')
local deliveries = require('prototypes.deliveries')
local shuttles = require('prototypes.shuttles')
local recipes = {{type = 'recipe-category', name = 'auto-fabricator'}}
local function item(name, amount) return {type = 'item', name = name, amount = amount} end

deliveries.append_recipes(recipes, deliveries.standard)
recipes[#recipes + 1] = {
    type = 'recipe', name = 'ground-auto-fabricator', enabled = false, auto_recycle = false, energy_required = 1000,
    ingredients = {item('ground-fabricator-component', 4)}, results = {item('ground-auto-fabricator', 1)},
    icon = '__expanded-rocket-payloads-continued__/graphic/auto-fabricator-32.png', icon_size = 32,
    subgroup = 'buildings', categories = {'satellite-crafting'}, order = 'a',
}
recipes[#recipes + 1] = {
    type = 'recipe', name = 'orbital-fabricator-component', enabled = false, auto_recycle = false, energy_required = 1500,
    ingredients = util.select({
        item('advanced-assembler', 100), item('autonomous-space-mining-drone', 10), item('centrifuge', 250),
        item('chemical-plant', 100), item('electric-furnace', 500), item('oil-refinery', 50),
        item('satellite-bus', 200), item('satellite-communications', 500),
        item('satellite-flight-computer', 250), item('bulk-inserter', 500),
    }, nil, {item(util.electromagnetic_plant, 100), item(util.cryogenic_plant, 100), item(util.foundry, 200)}),
    results = {item('orbital-fabricator-component', 1)}, categories = {'satellite-crafting'}, subgroup = 'space-mining',
}
recipes[#recipes + 1] = shuttles.assembly(4)
recipes[#recipes + 1] = {
    type = 'recipe', name = 'refurbish-fabricator-shuttle', energy_required = 800, enabled = false, auto_recycle = false,
    ingredients = {
        {type = 'fluid', name = 'water', amount = 20000}, item('landed-fabricator-shuttle', 1),
        item('orbital-fabricator-component', 1), item('rocket-fuel', 2000), item('stone-brick', 5000),
    },
    results = {item('fabricator-shuttle', 1), item('ground-fabricator-component', 1)},
    icon = '__expanded-rocket-payloads-continued__/graphic/landed-fabricator-shuttle-32.png', icon_size = 32,
    subgroup = 'shuttle-processies', order = 'b', categories = {'satellite-crafting'},
}
deliveries.append_recipes(recipes, deliveries.extra)
data:extend(recipes)
