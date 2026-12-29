-- Early machine pass. Keep the later Oberhaul, Beta 8 and top-tier quality
-- limits at their own stages: other mods can still replace machines in between.
local machines, drills = data.raw["assembling-machine"], data.raw["mining-drill"]
local function assign(group, name, key, value)
    local machine = group and group[name]
    if machine then machine[key] = value end
end

local function append_categories(categories, seen, list)
    if not list then return end
    for _, name in ipairs(list) do
        if not seen[name] then
            seen[name] = true
            categories[#categories + 1] = name
        end
    end
end

-- Condensers need the two electronics categories. Give each tier its own
-- list; in particular a Miles machine must not mutate its Bob donor.
local electronics = {}
for _, name in ipairs({"electronics", "electronics-with-fluid"}) do
    if data.raw["recipe-category"][name] then electronics[#electronics + 1] = name end
end
local function assembler(name, limit, donor)
    local machine = machines[name]
    if not machine then return end
    local categories, seen = {}, {}
    append_categories(categories, seen, machine.crafting_categories)
    append_categories(categories, seen, electronics)
    if donor then append_categories(categories, seen, donor.crafting_categories) end
    machine.crafting_categories = categories
    if limit then machine.ingredient_count = limit end
    return machine
end
assembler("burner-assembling-machine", 5)
for i, limit in ipairs({6, 7, 9, 12, 15, 20}) do
    assembler((i < 4 and "assembling-machine-" or "bob-assembling-machine-") .. i, limit)
end
local reference = machines["bob-assembling-machine-6"]
for i = 7, 9 do
    local machine = assembler("assembling-machine-" .. i, nil, reference)
    if machine and reference then
        for _, field in ipairs({"allowed_effects", "allowed_module_categories", "circuit_connector"}) do
            machine[field] = table.deepcopy(reference[field])
        end
        machine.circuit_wire_max_distance = reference.circuit_wire_max_distance
        machine.module_specification = nil
    end
end
local electronic = settings.startup["bobmods-assembly-electronicmachines"]
if electronic and electronic.value then
    for i, limit in ipairs({6, 10, 16}) do assign(machines, "bob-electronics-machine-" .. i, "ingredient_count", limit) end
end

local function item(name, amount) return {type = "item", name = name, amount = amount} end
require("tweaks.recipe.fixed-bill").inputs({
    ["burner-assembling-machine"] = {item("motor", 4), item("stone-brick", 10), item("iron-plate", 24)},
    ["assembling-machine-1"] = {item("iron-plate", 25), item("iron-gear-wheel", 25), item("bob-basic-circuit-board", 25),
        item("electric-motor", 4), item("burner-assembling-machine", 1)},
    ["assembling-machine-2"] = {item("assembling-machine-1", 2), item("basic-structure-components", 1),
        item("electric-motor", 4), item("electronic-circuit", 25)},
})

-- The first Angel machine has no suffix. Missing intermediate tiers must
-- not move a neighbour's price or slots down the series.
local function series(base, field, values, first)
    for i, value in ipairs(values) do
        assign(machines, i == 1 and (first or base) or base .. "-" .. i, field, value)
    end
end
series("angels-liquifier", "energy_usage", {"200kW", "225kW", "275kW", "375kW"})
series("angels-electrolyser", "energy_usage", {"1500kW", "2000kW", "2500kW", "3000kW"})
assign(machines, "angels-casting-machine-4", "energy_usage", "350kW")
assign(machines, "angels-sintering-oven-4", "energy_usage", "350kW")
assign(machines, "angels-strand-casting-machine-4", "energy_usage", "300kW")
assign(machines, "centrifuge", "energy_usage", "950kW")

local slots = "module_slots"
assign(machines, "assembling-machine-2", slots, 1)
assign(drills, "electric-mining-drill", slots, 2)
assign(drills, "bob-mining-drill-1", slots, 3)
series("angels-ore-sorting-facility", slots, {1, 2, 3, 4, 4})
for _, family in ipairs({"ore-processing-machine", "pellet-press", "powder-mixer", "electrolyser"}) do
    series("angels-" .. family, slots, {0, 1, 2, 3})
end
for _, family in ipairs({"blast-furnace", "chemical-furnace", "induction-furnace", "strand-casting-machine",
                        "sintering-oven", "separator", "gas-refinery-small", "steam-cracker"}) do
    series("angels-" .. family, slots, {1, 2, 2, 3})
end
series("angels-casting-machine", slots, {1, 2, 3, 4})
series("angels-air-filter", slots, {1, 2})
series("angels-gas-refinery", slots, {1, 2, 3, 3})
series("angels-advanced-chemical-plant", slots, {2, 3})
series("angels-chemical-plant", slots, {1, 2, 3, 4}, "chemical-plant")
series("angels-oil-refinery", slots, {1, 2, 3, 4}, "oil-refinery")
assign(data.raw.furnace, "angels-flare-stack", slots, 1)
for i, name in ipairs({"centrifuge", "bob-centrifuge-2", "bob-centrifuge-3"}) do
    assign(machines, name, slots, i)
    assign(machines, name, "allowed_effects", {"consumption", "speed", "pollution"})
end
series("bi-bio-farm", slots, {1, 2, 3})
series("bi-bio-greenhouse", slots, {1, 2, 3})
