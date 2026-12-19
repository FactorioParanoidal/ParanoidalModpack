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
-- A reused recipe ID can remove the last witness for a different fluid.
-- Count references so this only touches the two recipes involved.
local present = {}
for category in pairs(port.voids) do present[category] = {} end
local function index_void(recipe, delta)
    local fluids = present[bobmods.lib.recipe.get_category(recipe)]
    if not (fluids and recipe.ingredients) then return end
    for _, ingredient in pairs(recipe.ingredients) do
        if ingredient.type == "fluid" and ingredient.name then
            local name = ingredient.name
            local count = (fluids[name] or 0) + delta
            fluids[name] = count > 0 and count or nil
        end
    end
end
for _, recipe in pairs(data.raw.recipe) do index_void(recipe, 1) end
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
            recipe.crafting_machine_tint = {primary = table.deepcopy(fluid.base_color), secondary = table.deepcopy(fluid.flow_color)}
            recipe.order = fluid.order
            local previous = data.raw.recipe[recipe.name]
            if previous then index_void(previous, -1) end
            data:extend({recipe})
            index_void(recipe, 1)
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
    if not products then return end
    for _, product in pairs(products) do
        if (product.type or "item") == "item" then
            local key = product.name and "name" or product.item and "item" or 1
            local name = merged[product[key]]
            if name then product[key] = name end
        end
    end
end
for _, recipe in pairs(data.raw.recipe) do
    replace_products(recipe.ingredients)
    replace_products(recipe.results)
    if merged[recipe.result] then recipe.result = merged[recipe.result] end
    if merged[recipe.main_product] then recipe.main_product = merged[recipe.main_product] end
end
local function replace_drops(group)
    if not group then return end
    for _, prototype in pairs(group) do
        local mining = prototype.minable
        if mining then
            replace_products(mining.results)
            if merged[mining.result] then mining.result = merged[mining.result] end
        end
        -- 2.1 loot is an array of ItemProductPrototype (name, not item).
        replace_products(prototype.loot)
    end
end
for kind in pairs(defines.prototypes.entity) do replace_drops(data.raw[kind]) end
replace_drops(data.raw.tile)
replace_drops(data.raw["asteroid-chunk"])
for kind in pairs(defines.prototypes.item) do
    for _, prototype in pairs(data.raw[kind] or {}) do
        if merged[prototype.burnt_result] then prototype.burnt_result = merged[prototype.burnt_result] end
        if merged[prototype.spoil_result] then prototype.spoil_result = merged[prototype.spoil_result] end
        replace_products(prototype.rocket_launch_products)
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
