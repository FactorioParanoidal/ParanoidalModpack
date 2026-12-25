-- Selected energy decisions, not a blanket rollback. Must run after OV, flowfix and menu/icon patches.
local util = require("util")
local port = require("tweaks.custom.energy-port-data")
local container_fuel = require("tweaks.custom.energy-port-containers")
local function apply(prototype, fields)
    assert(prototype, "Энергетический порт: отсутствует прототип")
    for key, value in pairs(fields) do
        -- Factorio 2.1: the Beta 8 data keeps the 2.0 names; recipe category is categories[1] (the other
        -- categories kept), item fuel_category is the list fuel_categories.
        if key == "category" and prototype.type == "recipe" then
            bobmods.lib.recipe.set_main_category(prototype, value)
        elseif key == "fuel_category" then
            prototype.fuel_categories = {value}
            prototype.fuel_category = nil
        else
            prototype[key] = table.deepcopy(value)
        end
    end
end
for name, fields in pairs(port.items) do apply(data.raw.item[name], fields) end
for name, fields in pairs(port.recipes) do apply(data.raw.recipe[name], fields) end
for _, entry in ipairs(port.entities) do apply(data.raw[entry.type][entry.name], entry.fields) end
local boiler = data.raw.boiler["bi-bio-boiler"]
boiler.energy_source = table.deepcopy(boiler.energy_source)
boiler.energy_source.effectivity = port.bio_effectivity
bobmods.lib.tech.add_prerequisite("bob-steam-turbine-1", "bob-cobalt-processing")

for name, fields in pairs(port.fluids) do
    apply(data.raw.fluid[name], fields)
    container_fuel.apply_explicit(data.raw, port.barrels[name], fields, util)
end

-- 2026-10-25 user decision (variant B): close energy-from-nothing at the raw sources by amounts only.
-- Coal cracking ~x1.5 like a ladder step; propene from methanol 80 -> 45.
local amount_fixes = {
    {recipe = "angels-coal-cracking-1", key = "ingredients", name = "coal", amount = 20},
    {recipe = "angels-coal-cracking-2", key = "ingredients", name = "coal", amount = 12},
    {recipe = "angels-gas-propene", key = "results", name = "angels-gas-propene", amount = 45},
}
for _, fix in ipairs(amount_fixes) do
    local recipe = assert(data.raw.recipe[fix.recipe], fix.recipe)
    local rows, kind = recipe[fix.key], fix.key == "ingredients" and "item" or "fluid"
    local changed
    for i, entry in ipairs(rows) do
        if (entry.type or "item") == kind and (entry.name or entry[1]) == fix.name then
            changed = changed or table.deepcopy(rows)
            if entry.name then changed[i].amount = fix.amount else changed[i][2] = fix.amount end
        end
    end
    recipe[fix.key] = assert(changed, "Энергетический порт: " .. fix.recipe .. " отсутствует " .. fix.name)
end

-- 2026-10-25 user decision (variant A): preserve the late reciprocal-recipe policy and its phase.
container_fuel.apply_recipes(data.raw, util)

-- Clone one existing recipe per building: same batch/time/emissions as that building's recipes.
local templates = {
    ["angels-chemical-void"] = "angels-chemical-void-angels-gas-compressed-air",
    ["angels-water-void"] = "angels-water-void-clowns-water-radioactive-waste",
}
-- Never replace another recipe just because it has the generated ID.
-- The coverage index is monotonic: only missing routes are added.
local present = {}
for category in pairs(port.voids) do present[category] = {} end
local function index_void(recipe)
    local fluids = present[bobmods.lib.recipe.get_category(recipe)]
    if not (fluids and recipe.ingredients) then return end
    for _, ingredient in pairs(recipe.ingredients) do
        if ingredient.type == "fluid" and ingredient.name then
            fluids[ingredient.name] = true
        end
    end
end
for _, recipe in pairs(data.raw.recipe) do index_void(recipe) end
local function free_id(base)
    if not data.raw.recipe[base] then return base end
    local prefix = "paranoidal-" .. base
    local id, suffix = prefix, 1
    while data.raw.recipe[id] do
        suffix = suffix + 1
        id = prefix .. "-" .. suffix
    end
    return id
end
for category, names in pairs(port.voids) do
    for _, name in ipairs(names) do
        if not present[category][name] then
            local recipe = table.deepcopy(assert(data.raw.recipe[templates[category]]))
            local fluid = assert(data.raw.fluid[name])
            recipe.name = free_id(category .. "-" .. name)
            recipe.ingredients[1].name = name
            recipe.localised_name = {"recipe-name." .. category, {"fluid-name." .. name}}
            recipe.icons = table.deepcopy(fluid.icons)
            recipe.icon, recipe.icon_size = fluid.icon, fluid.icon_size
            recipe.crafting_machine_tint = {primary = table.deepcopy(fluid.base_color), secondary = table.deepcopy(fluid.flow_color)}
            recipe.order = fluid.order
            data:extend({recipe})
            index_void(recipe)
        end
    end
end

local merged = {
    ["wood-bricks"] = "angels-wood-bricks",
    ["pellet-coke"] = "angels-pellet-coke",
    ["wood-charcoal"] = "angels-wood-charcoal",
    ["angels-uranium-fuel-cell"] = "uranium-fuel-cell",
}
local aliases = require("tweaks.recipe.item-aliases")
local ok, conflict = aliases.recipes(data.raw.recipe, merged)
if not ok then
    log("Энергетический порт: прежнее топливо сохранено из-за несовместимой замены: " .. conflict)
    return
end
aliases.triggers(data.raw.technology, merged)
aliases.other_products(data.raw, merged)
-- Recipe IDs for the nine solid-fuel methods are retained: machines keep their chosen method.
-- The obsolete 100-cell recipe is hidden.
local obsolete = data.raw.recipe["angels-uranium-fuel-cell"]
if obsolete then
    obsolete.hidden, obsolete.enabled = true, false
    obsolete.hide_from_player_crafting, obsolete.hide_from_signal_gui = true, true
end
require("tweaks.technology.unlock-batch").remove_where(function(name) return name == "angels-uranium-fuel-cell" end)
for old in pairs(merged) do data.raw.item[old] = nil end

-- Existing three black cylinders, identical for the common item and all four methods.
local icon = "__zzzparanoidal__/graphics/petrochem-fluid-menu-beta8/db864c41bc72dc20dbf6.png"
for _, name in ipairs({"angels-pellet-coke", "bi-pellet-coke", "bi-coke-coal", "bi-pellet-coke-2"}) do
    local recipe = data.raw.recipe[name]
    if recipe then
        recipe.icons, recipe.icon, recipe.icon_size = nil, icon, 64
        recipe.localised_name = {"item-name.angels-pellet-coke"}
    end
end
local pellet = data.raw.item["angels-pellet-coke"]
pellet.icons, pellet.icon, pellet.icon_size = nil, icon, 64
pellet.pictures = {filename = icon, size = 64, scale = 0.5, mipmap_count = 4}
