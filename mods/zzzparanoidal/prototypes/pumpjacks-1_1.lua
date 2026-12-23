-- Bob Mining 1.1: restore the missing fourth pumpjack.
-- Keep Bob's existing top-tier ID so placed entities, items and blueprints survive.
local drills = data.raw["mining-drill"]
local option = settings.startup["bobmods-mining-pumpjacks"]
if option and not option.value then return end
local source, previous = drills["bob-pumpjack-3"], drills["bob-pumpjack-2"]
if not (source and previous and previous.fast_replaceable_group == source.fast_replaceable_group
    and data.raw.item[previous.name] and data.raw.item[source.name] and data.raw.recipe[source.name]
    and data.raw.technology["bob-pumpjacks-3"] and data.raw.technology["bob-pumpjacks-4"]) then return end

local name = "paranoidal-pumpjack-4"
local entity = table.deepcopy(source)
entity.name = name
entity.localised_name = {"entity-name." .. name}
local mining = entity.minable
if not mining then return end
if mining.results then
    local found = false
    for _, row in ipairs(mining.results) do
        if (row.type or "item") == "item" and (row.name or row[1]) == source.name then
            if row.name then row.name = name else row[1] = name end
            found = true
        end
    end
    if not found then return end
elseif mining.result == source.name then mining.result = name
else return end
entity.placeable_by = nil
entity.next_upgrade = "bob-pumpjack-3"
entity.mining_speed = 4
entity.energy_usage = "306kW"
entity.module_slots = 5
entity.max_health = 350

local item = table.deepcopy(data.raw.item["bob-pumpjack-3"])
item.name = name
item.place_result = name
item.localised_name = {"entity-name." .. name}
item.order = "b[fluids]-b[pumpjack-4]"

local recipe = table.deepcopy(data.raw.recipe["bob-pumpjack-3"])
recipe.name = name
recipe.localised_name = {"entity-name." .. name}
recipe.results = {{type = "item", name = name, amount = 1}}
recipe.main_product = name
recipe.enabled = false

local technology = table.deepcopy(data.raw.technology["bob-pumpjacks-4"])
technology.name = "paranoidal-pumpjacks-4"
technology.localised_name = {"technology-name.paranoidal-pumpjacks-4"}
technology.prerequisites = {"bob-pumpjacks-3"}
technology.effects = {{type = "unlock-recipe", recipe = name}}
technology.research_trigger = nil
technology.unit = {
    count = 100, time = 30,
    ingredients = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1}, {"production-science-pack", 1}},
}
local prototypes = {entity, item, recipe, technology}
local corpse = data.raw.corpse[source.corpse]
if corpse then
    corpse = table.deepcopy(corpse)
    corpse.name = name .. "-remnants"
    entity.corpse = corpse.name
    prototypes[#prototypes + 1] = corpse
end
data:extend(prototypes)

previous.next_upgrade = name
source.next_upgrade = nil
source.module_slots = 6
source.max_health = 400
-- Здоровье растёт по цепочке улучшений с шагом 50: pumpjack 200 → 250 → 300 → 350 → 400.
-- В Bob 2.0 у MK1 150 — меньше, чем у обычной качалки, которая в него улучшается.
for tier_name, health in pairs({["bob-pumpjack-1"] = 250, ["bob-pumpjack-2"] = 300}) do
    if drills[tier_name] then drills[tier_name].max_health = health end
end
source.localised_name = {"entity-name.paranoidal-pumpjack-5"}
data.raw.item["bob-pumpjack-3"].localised_name = {"entity-name.paranoidal-pumpjack-5"}
data.raw.item["bob-pumpjack-3"].order = "b[fluids]-b[pumpjack-5]"
