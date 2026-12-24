-- Integrate only complete ingredient sets. Bob's machine tiers can be turned
-- off independently; a missing tier must not leave a partly priced recipe.
local items, recipes = data.raw.item, data.raw.recipe
local function stack(name, amount) return {type = 'item', name = name, amount = amount} end
local function replace(name, ingredients)
    local recipe = recipes[name]
    if not recipe then return end
    for _, part in ipairs(ingredients) do
        if not items[part.name] then return end
    end
    recipe.ingredients = ingredients
end
local function enabled(key) return settings.startup['ERPCTbaAB2-' .. key].value end
local function choose(flag, alternative, fallback)
    if flag and items[alternative] then return alternative end
    return fallback
end

local bulk = choose(true, 'bulk-inserter', 'stack-inserter')
local lab = choose(mods.bobtech and data.raw.lab['bob-lab-2'], 'bob-lab-2', 'lab')
local radar = choose(mods.bobwarfare, 'bob-radar-5', 'radar')
local concrete = choose(mods.angelssmelting and mods.angelspetrochem, 'angels-reinforced-concrete-brick', 'refined-concrete')
concrete = choose(mods.extendedangels and enabled('use-titanium-concrete'), 'angels-titanium-concrete-brick', concrete)
local petrochem = mods.angelspetrochem and enabled('use-petrochem-buildings')
local refinery = choose(petrochem, 'angels-oil-refinery-4', 'oil-refinery')
local chemical = choose(petrochem, 'angels-chemical-plant-4', 'chemical-plant')
local centrifuge = choose(mods['paranoidal-clowns'], 'bob-centrifuge-3', 'centrifuge')

replace('advanced-assembler', {
    stack('bob-assembling-machine-6', 50), stack('bob-advanced-processing-unit', 200),
    stack('bob-nitinol-alloy', 200), stack('bob-titanium-plate', 400), stack(bulk, 10), stack(concrete, 400),
})
replace('autonomous-space-mining-drone', {
    stack('bob-assembling-machine-6', 100), stack('bob-mining-drill-4', 1000), stack('rocket-fuel', 200),
    stack('radioisotope-thermoelectric-generator', 100), stack('satellite-bus', 30),
    stack('satellite-communications', 1), stack('satellite-flight-computer', 50), stack('satellite-radar', 10),
    stack('satellite-thruster', 10), stack(bulk, 100),
})
replace('ground-auto-fabricator', {stack('ground-fabricator-component', 10)})
replace('ground-telescope', {
    stack('electric-engine-unit', 1000), stack('bob-nitinol-alloy', 1000), stack('processing-unit', 500),
    stack('telescope-components', 1), stack('bob-titanium-plate', 1000), stack('bob-tungsten-pipe', 1000),
    stack(concrete, 1000),
})
replace('orbital-fabricator-component', {
    stack('advanced-assembler', 100), stack('autonomous-space-mining-drone', 10), stack('bob-electric-furnace-3', 500),
    stack(refinery, 50), stack('satellite-bus', 200), stack('satellite-communications', 500),
    stack('satellite-flight-computer', 250), stack(bulk, 500), stack(chemical, chemical == 'chemical-plant' and 10 or 100),
    stack(centrifuge, 250),
})
replace('radioisotope-thermoelectric-generator', {
    stack('bob-insulated-cable', 500), stack('processing-unit', 100), stack('bob-titanium-plate', 100),
    stack('uranium-fuel-cell', 100),
})
replace('satellite-battery', {
    stack('bob-insulated-cable', 100), stack('bob-large-accumulator-3', 150), stack('processing-unit', 10), stack('power-switch', 1),
})
replace('satellite-bus', {
    stack('electric-engine-unit', 50), stack('bob-gilded-copper-cable', 1000), stack('low-density-structure', 200),
})
local communications = {stack('electric-engine-unit', 10), stack('low-density-structure', 20), stack('processing-unit', 10)}
local disable_ports = settings.startup['bobmods-logistics-disableroboports']
if items['bob-roboport-4'] and not (disable_ports and disable_ports.value) then
    communications[#communications + 1] = stack('bob-roboport-4', 5)
else
    communications[#communications + 1] = stack('bob-robochest-4', 4)
    communications[#communications + 1] = stack('bob-logistic-zone-expander-4', 4)
    communications[#communications + 1] = stack('bob-robo-charge-port-large-4', 3)
end
local beacon = choose(mods.bobmodules, 'bob-beacon-3', 'beacon')
communications[#communications + 1] = stack(beacon, beacon == 'beacon' and 15 or 5)
replace('satellite-communications', communications)

-- The two wire shortcuts in 2.1 are cursor-only. Keep ERP's physical cable
-- quantity until the pack's late RCU replacement owns this entire ingredient list.
replace('satellite-flight-computer', {
    stack('bob-advanced-processing-unit', 300), stack('copper-cable', 1000), stack('processing-unit', 100),
})
replace('satellite-radar', {
    stack('electric-engine-unit', 10), stack('low-density-structure', 20), stack('processing-unit', 30), stack(radar, 100),
})
replace('satellite-solar-array', {
    stack('electric-engine-unit', 10), stack('bob-gilded-copper-cable', 400), stack('bob-insulated-cable', 500),
    stack('low-density-structure', 10), stack('power-switch', 1), stack('bob-solar-panel-3', 10),
})
replace('satellite-thruster', {
    stack('low-density-structure', 50), stack('processing-unit', 10), stack('rocket-fuel', 200),
    stack('engine-unit', 150), stack('electric-engine-unit', 150),
})
replace('space-lab-payload', {
    stack('satellite-bus', 1), stack('satellite-battery', 1), stack('satellite-communications', 1),
    stack('satellite-flight-computer', 1), stack('satellite-solar-array', 1), stack(lab, 200),
})
replace('telescope-components', {
    stack('electric-engine-unit', 50), stack('low-density-structure', 100), stack('satellite-flight-computer', 10),
    stack(lab, 100), stack(radar, 2000), stack(concrete, 10000),
})

-- Paranoidal accepts these samples only at the data centre. Do not feed
-- them into other mods' lab collectors only to remove them in final fixes.
if lab == 'bob-lab-2' and not mods.zzzparanoidal then
    local machine = data.raw.lab[lab]
    local inputs = require('__boblibrary__/private-list')(machine.inputs)
    local seen = {}
    for _, input in ipairs(inputs) do seen[input] = true end
    for _, tool in ipairs({'planetary-data', 'station-science'}) do
        if not seen[tool] and bobmods.lib.item.exists("item", tool) then inputs[#inputs + 1] = tool end
    end
    machine.inputs = inputs
end
