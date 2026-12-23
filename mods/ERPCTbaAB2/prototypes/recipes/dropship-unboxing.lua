-- Each ore is an independent roll. The two tables are alternatives: switching
-- to the small refining batches does not append the large Bob/Clowns batches.
local items = data.raw.item
local results = {}
local function roll(name, first, last, probability)
    if not items[name] then return end
    local product = {type = 'item', name = name, independent_probability = probability}
    if first == last then product.amount = first
    else product.amount_min, product.amount_max = first, last end
    results[#results + 1] = product
end

local refining = mods.angelsrefining and settings.startup['ERPCTbaAB2-give-refining-ores'].value
if refining then
    for i = 1, 6 do
        if not items['angels-ore' .. i] then refining = false; break end
    end
end
if refining then
    roll('angels-ore1', 10, 50, 0.65)
    roll('angels-ore3', 20, 50, 0.30)
    roll('angels-ore6', 30, 50, 0.22)
    roll('angels-ore5', 20, 40, 0.25)
    roll('angels-ore4', 10, 30, 0.12)
    roll('angels-ore2', 15, 30, 0.13)
    if mods.angelssmelting then roll('angels-platinum-ore', 1, 5, 0.01) end
else
    roll('iron-ore', 1000, 5000, 0.65)
    roll('copper-ore', 2000, 4000, 0.35)
    roll('bob-nickel-ore', 3000, 5000, 0.22)
    roll('bob-bauxite-ore', 2000, 4000, 0.25)
    roll('bob-cobalt-ore', 1000, 3000, 0.12)
    roll('bob-gold-ore', 1500, 3000, 0.22)
    if mods.angelssmelting then roll('angels-platinum-ore', 500, 2500, 0.08) end
    if mods['paranoidal-clowns'] then
        roll('clowns-osmium-ore', 5, 5, 0.15)
        roll('clowns-magnesium-ore', 10, 10, 0.20)
    end
end
local sorting = mods.angelssmelting and data.raw['recipe-category']['angels-ore-sorting']
data:extend({{
    type = 'recipe', name = 'random-dropship-unboxing',
    icon = '__ERPCTbaAB2__/graphics/icons/random-dropship.png', icon_size = 32,
    categories = {sorting and 'angels-ore-sorting' or 'satellite-crafting'},
    energy_required = 10, enabled = false, subgroup = 'space-mining',
    ingredients = {{type = 'item', name = 'random-dropship', amount = 1}}, results = results,
}})
