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
data.raw.boiler["bi-bio-boiler"].energy_source.effectivity = port.bio_effectivity

local prerequisites = data.raw.technology["bob-steam-turbine-1"].prerequisites
local found = false
for _, name in ipairs(prerequisites) do if name == "bob-cobalt-processing" then found = true end end
if not found then prerequisites[#prerequisites + 1] = "bob-cobalt-processing" end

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
    local found = false
    for _, entry in pairs(assert(data.raw.recipe[fix.recipe], fix.recipe)[fix.key]) do
        if entry.name == fix.name then entry.amount, found = fix.amount, true end
    end
    assert(found, "Энергетический порт: " .. fix.recipe .. " отсутствует " .. fix.name)
end

-- 2026-10-25 user decision (variant A): preserve the late reciprocal-recipe policy and its phase.
container_fuel.apply_recipes(data.raw, util)

-- Clone one existing recipe per building: same batch/time/emissions as that building's recipes.
local templates = {
    ["angels-chemical-void"] = "angels-chemical-void-angels-gas-compressed-air",
    ["angels-water-void"] = "angels-water-void-clowns-water-radioactive-waste",
}
local function index_void(recipe, present)
    local fluids = present[bobmods.lib.recipe.get_category(recipe)]
    if fluids and recipe.ingredients then
        for _, ingredient in pairs(recipe.ingredients) do
            if ingredient.type == "fluid" and ingredient.name then fluids[ingredient.name] = true end
        end
    end
end
local function collect_voids()
    local present = {}
    for category in pairs(port.voids) do present[category] = {} end
    for _, recipe in pairs(data.raw.recipe) do index_void(recipe, present) end
    return present
end
local present = collect_voids()
for category, names in pairs(port.voids) do
    for _, name in ipairs(names) do
        if not present[category][name] then
            local recipe = table.deepcopy(assert(data.raw.recipe[templates[category]]))
            local fluid = assert(data.raw.fluid[name])
            recipe.name = category .. "-" .. name
            recipe.ingredients[1].name = name
            recipe.localised_name = {"recipe-name." .. category, {"fluid-name." .. name}}
            recipe.icons = table.deepcopy(fluid.icons)
            recipe.icon, recipe.icon_size = fluid.icon, fluid.icon_size
            recipe.crafting_machine_tint = {primary = fluid.base_color, secondary = fluid.flow_color}
            recipe.order = fluid.order
            local replaced = data.raw.recipe[recipe.name] ~= nil
            data:extend({recipe})
            -- An overwritten recipe may have been the last witness for another fluid.
            if replaced then present = collect_voids() else index_void(recipe, present) end
        end
    end
end

local merged = {
    ["wood-bricks"] = "angels-wood-bricks",
    ["pellet-coke"] = "angels-pellet-coke",
    ["wood-charcoal"] = "angels-wood-charcoal",
    ["angels-uranium-fuel-cell"] = "uranium-fuel-cell",
}
local function replace_products(products)
    for _, product in pairs(products or {}) do
        if (product.type or "item") == "item" then
            if merged[product.name] then product.name = merged[product.name] end
            if merged[product[1]] then product[1] = merged[product[1]] end
        end
    end
end
for _, recipe in pairs(data.raw.recipe) do
    replace_products(recipe.ingredients)
    replace_products(recipe.results)
    if merged[recipe.result] then recipe.result = merged[recipe.result] end
    if merged[recipe.main_product] then recipe.main_product = merged[recipe.main_product] end
end
for _, prototypes in pairs(data.raw) do
    for _, prototype in pairs(prototypes) do
        if prototype.minable then
            replace_products(prototype.minable.results)
            if merged[prototype.minable.result] then prototype.minable.result = merged[prototype.minable.result] end
        end
        for _, loot in pairs(prototype.loot or {}) do
            if merged[loot.item] then loot.item = merged[loot.item] end
        end
        if merged[prototype.burnt_result] then prototype.burnt_result = merged[prototype.burnt_result] end
    end
end
-- Recipe IDs for the nine solid-fuel methods are retained: machines keep their chosen method.
-- The obsolete 100-cell recipe is hidden.
local obsolete = data.raw.recipe["angels-uranium-fuel-cell"]
obsolete.hidden, obsolete.enabled = true, false
obsolete.hide_from_player_crafting, obsolete.hide_from_signal_gui = true, true
for _, technology in pairs(data.raw.technology) do
    for i = #(technology.effects or {}), 1, -1 do
        local effect = technology.effects[i]
        if effect.type == "unlock-recipe" and effect.recipe == obsolete.name then table.remove(technology.effects, i) end
    end
end
for old in pairs(merged) do data.raw.item[old] = nil end

-- Existing three black cylinders, identical for the common item and all four methods.
local icon = "__zzzparanoidal__/graphics/petrochem-fluid-menu-beta8/db864c41bc72dc20dbf6.png"
for _, name in ipairs({"angels-pellet-coke", "bi-pellet-coke", "bi-coke-coal", "bi-pellet-coke-2"}) do
    local recipe = data.raw.recipe[name]
    recipe.icons, recipe.icon, recipe.icon_size = nil, icon, 64
    recipe.localised_name = {"item-name.angels-pellet-coke"}
end
local pellet = data.raw.item["angels-pellet-coke"]
pellet.icons, pellet.icon, pellet.icon_size = nil, icon, 64
pellet.pictures = {filename = icon, size = 64, scale = 0.5, mipmap_count = 4}
