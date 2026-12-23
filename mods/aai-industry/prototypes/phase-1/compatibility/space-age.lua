for _,item in pairs ({
    {name = "burner-turbine", capacity = 20},
    {name = "fuel-processor", capacity = 20},
    {name = "industrial-furnace", capacity = 10},
    {name = "processed-fuel", capacity = 20 * 100},
    {name = "electric-motor", capacity = 400},
    {name = "motor", capacity = 800},
    {name = "concrete-wall", capacity = 50},
    {name = "steel-wall", capacity = 25},
    {name = "logistic-robot", capacity = 50},
    {name = "construction-robot", capacity = 50},
}) do
    local prototype = data.raw.item[item.name]
    if prototype then prototype.weight = 1000000 / item.capacity end
end

local boiler = data.raw.boiler.boiler
local machines = data.raw["assembling-machine"]
local assembler = machines["burner-assembling-machine"]
local function inherit_conditions(machine)
    if boiler and machine then machine.surface_conditions = table.deepcopy(boiler.surface_conditions) end
end
inherit_conditions(data.raw["burner-generator"]["burner-turbine"])
inherit_conditions(machines["fuel-processor"])
inherit_conditions(assembler)
if mods["space-age"] then
    local categories = data.raw["recipe-category"]
    if assembler then
        local list = table.deepcopy(assembler.crafting_categories)
        local seen = {}
        for _, name in ipairs(list) do seen[name] = true end
        for _, name in ipairs({"pressing", "electronics"}) do
            if categories[name] and not seen[name] then list[#list + 1] = name end
        end
        assembler.crafting_categories = list
    end
    local pole = data.raw.recipe["small-iron-electric-pole"]
    if pole and categories.electronics then pole.categories = {"electronics"} end
end
