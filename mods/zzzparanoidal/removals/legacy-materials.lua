-- Retire only named Paranoidal branches, after material substitution and before recycling/IC.
-- Keep the upstream definitions until here: Angels and Reskins read their artwork at load time.
if mods["space-age"] or mods["paranoidal-space-age-filter"] or mods["space-exploration"] then return {} end

local raw = data.raw
local items, recipes = raw.item, raw.recipe
local groups, item_owner, recipe_owner = {}, {}, {}
local fluid_owner, entity_owner, entity_types, category_owner, technology_owner = {}, {}, {}, {}, {}
local has_projectiles = false

local function retired(prototype, by_factoriopedia)
    return prototype and (prototype.hidden or (by_factoriopedia and prototype.hidden_in_factoriopedia))
end

local function orphan_disposal(recipe, fluid)
    local input, output = recipe.ingredients, recipe.results
    if not input or not output or #input ~= 1 or #output ~= 1 then return false end
    local category = recipe.categories and recipe.categories[1]
    local marker = ({["angels-water-void"] = "angels-water-void", ["angels-chemical-void"] = "angels-chemical-void"})[category]
    return marker and #recipe.categories == 1 and input[1].type == "fluid" and input[1].name == fluid
        and output[1].type == "item" and output[1].name == marker
end

local function branch(old_items, old_recipes, replacement, stale_unlock, extra)
    if replacement and (not items[replacement] or items[replacement].hidden) then return end
    extra = extra or {}
    local item_type = extra.item_type or "item"
    local branch_items = raw[item_type] or {}
    local entities = {}
    for kind, names in pairs(extra.entities or {}) do
        for _, name in ipairs(names) do
            if not retired((raw[kind] or {})[name], extra.factoriopedia) then return end
            entities[name] = kind
        end
    end
    for _, name in ipairs(extra.projectiles or {}) do
        if not (raw.projectile or {})[name] then return end
        entities[name] = "projectile"
    end
    for _, name in ipairs(old_items) do
        local item = branch_items[name]
        if not retired(item, extra.factoriopedia) or (item.place_result and not entities[item.place_result])
            or item.place_as_equipment_result or item.place_as_tile then return end
    end
    for _, name in ipairs(extra.fluids or {}) do
        if not retired(raw.fluid[name]) then return end
    end
    for _, name in ipairs(extra.technologies or {}) do
        local technology = raw.technology[name]
        if not retired(technology) or technology.enabled ~= false then return end
    end
    for _, name in ipairs(extra.categories or {}) do
        if not raw["recipe-category"][name] then return end
    end
    for _, name in ipairs(old_recipes) do
        local recipe = recipes[name]
        if not recipe then return end
        local exclusive = extra.exclusive_recipe and extra.exclusive_recipe[name]
        local void = extra.orphan_void and extra.orphan_void[name]
        if not ((recipe.hidden or extra.locked_recipe == name) and (recipe.enabled == false or (exclusive
            and recipe.categories and #recipe.categories == 1 and recipe.categories[1] == exclusive)))
            and not (void and orphan_disposal(recipe, void)) then return end
    end
    local group = {items = old_items, item_type = item_type, recipes = old_recipes,
        stale_unlock = stale_unlock, extra = extra, entities = entities}
    groups[#groups + 1] = group
    if extra.projectiles then has_projectiles = true end
    for _, name in ipairs(old_items) do item_owner[name] = group end
    for _, name in ipairs(old_recipes) do recipe_owner[name] = group end
    for _, name in ipairs(extra.fluids or {}) do fluid_owner[name] = group end
    for _, name in ipairs(extra.categories or {}) do category_owner[name] = group end
    for _, name in ipairs(extra.technologies or {}) do technology_owner[name] = group end
    for name, kind in pairs(entities) do entity_owner[name] = group; entity_types[name] = kind end
    return group
end

-- Only the item is removed by default: its homonymous smelting recipe often stays active.
for _, pair in ipairs({
    {"angels-bauxite-ore", "bob-bauxite-ore"}, {"angels-cobalt-ore", "bob-cobalt-ore"},
    {"angels-gold-ore", "bob-gold-ore"}, {"angels-lead-ore", "bob-lead-ore"},
    {"angels-nickel-ore", "bob-nickel-ore"}, {"angels-quartz", "bob-quartz"},
    {"angels-rutile-ore", "bob-rutile-ore"}, {"angels-silver-ore", "bob-silver-ore"},
    {"angels-tin-ore", "bob-tin-ore"}, {"angels-tungsten-ore", "tungsten-ore"},
    {"angels-zinc-ore", "bob-zinc-ore"},
    {"angels-plate-aluminium", "bob-aluminium-plate"}, {"angels-plate-cobalt", "bob-cobalt-plate"},
    {"angels-plate-glass", "bob-glass"}, {"angels-plate-gold", "bob-gold-plate"},
    {"angels-plate-lead", "bob-lead-plate"}, {"angels-plate-nickel", "bob-nickel-plate"},
    {"angels-plate-silver", "bob-silver-plate"}, {"angels-plate-steel", "steel-plate"},
    {"angels-plate-tin", "bob-tin-plate"}, {"angels-plate-titanium", "bob-titanium-plate"},
    {"angels-plate-tungsten", "tungsten-plate"}, {"angels-plate-zinc", "bob-zinc-plate"},
    {"angels-powder-silicon", "bob-silicon-powder"}, {"angels-powder-tungsten", "bob-powdered-tungsten"},
    {"angels-solder", "bob-solder"}, {"angels-solid-aluminium-oxide", "bob-alumina"},
    {"angels-solid-cobalt-oxide", "bob-cobalt-oxide"}, {"angels-solid-lead-oxide", "bob-lead-oxide"},
    {"angels-solid-silver-nitrate", "bob-silver-nitrate"}, {"angels-solid-tungsten-oxide", "bob-tungsten-oxide"},
    {"angels-wire-gold", "bob-gilded-copper-cable"}, {"angels-wire-tin", "bob-tinned-copper-cable"},
    {"angels-solid-resin", "resin"}, {"angels-solid-rubber", "bob-rubber"},
    {"angels-plutonium-239", "bob-plutonium-239"}, {"angels-thorium-232", "bob-thorium-232"},
    {"angels-thorium-ore", "bob-thorium-ore"}, {"stone-crushed", "angels-stone-crushed"},
}) do
    branch({pair[1]}, {}, pair[2])
end

-- These aliases still have a disabled recipe of their own, unlike the working
-- smelting recipes above. Keep an individual branch if its recipe was re-enabled.
for _, pair in ipairs({
    {"angels-silicon-wafer", "bob-silicon-wafer"}, {"bob-silicon-plate", "angels-mono-silicon"},
    {"bob-calcium-chloride", "angels-solid-calcium-chloride"}, {"bob-salt", "angels-solid-salt"},
    {"bob-lithium-chloride", "angels-solid-lithium"}, {"bob-limestone", "angels-solid-limestone"},
    {"bob-sodium-carbonate", "angels-solid-sodium-carbonate"}, {"bob-sodium-chlorate", "angels-solid-sodium-chlorate"},
    {"bob-sodium-hydroxide", "angels-solid-sodium-hydroxide"}, {"bob-sodium-perchlorate", "angels-solid-sodium-perchlorate"},
    {"carbon", "angels-solid-carbon"}, {"glass", "bob-glass"},
}) do
    branch({pair[1]}, recipes[pair[1]] and {pair[1]} or {}, pair[2])
end

-- Base creates these older container pairs before Angels adopts the canonical fluids.
-- Vanilla Team Production still supplies light-oil-barrel as a round input.
for _, pair in ipairs({
    {"ammonia-barrel", "angels-gas-ammonia-barrel"}, {"heavy-oil-barrel", "angels-liquid-naphtha-barrel"},
    {"bob-chlorine-barrel", "angels-gas-chlorine-barrel"},
    {"bob-glycerol-barrel", "angels-liquid-glycerol-barrel"}, {"bob-hydrogen-barrel", "angels-gas-hydrogen-barrel"},
    {"bob-nitric-acid-barrel", "angels-liquid-nitric-acid-barrel"}, {"bob-nitrogen-barrel", "angels-gas-nitrogen-barrel"},
    {"bob-nitrogen-dioxide-barrel", "angels-gas-nitrogen-dioxide-barrel"}, {"bob-oxygen-barrel", "angels-gas-oxygen-barrel"},
    {"bob-sulfur-dioxide-barrel", "angels-gas-sulfur-dioxide-barrel"}, {"bob-tungstic-acid-barrel", "angels-liquid-tungstic-acid-barrel"},
}) do
    branch({pair[1]}, {pair[1], "empty-" .. pair[1]}, pair[2])
end

-- The Base tutorial and Tight Spot enable the exact electronic-circuit recipe ID.
-- Keep it hidden and locked in Freeplay, without pulling the tablet back into the build.
local circuit, circuit_wood = recipes["electronic-circuit"], recipes["electronic-circuit-wood"]
local tablet_branch
if circuit and circuit.hidden and circuit.enabled == false and circuit_wood and not circuit_wood.hidden then
    tablet_branch = branch({"stone-tablet"}, {"stone-tablet"}, nil,
        {technology = "electronics", recipe = "stone-tablet"})
end
for _, metal in ipairs({"iron", "copper"}) do
    local prefix = "angels-" .. metal
    branch({prefix .. "-pebbles", prefix .. "-nugget", prefix .. "-slag"},
        {prefix .. "-pebbles", prefix .. "-pebbles-smelting", prefix .. "-nugget-smelting"})
end
branch({"angels-motor-casing-0", "angels-mold-expendable", "angels-mold-non-expendable", "angels-spent-mold-non-expendable"},
    {"angels-casing-resin-mold", "angels-mold-expendable", "angels-mold-non-expendable", "angels-mold-non-expendable-wash"})
branch({"angels-rod-steel", "angels-rod-stack-steel"},
    {"angels-rod-steel", "angels-rod-steel-2", "angels-rod-stack-steel", "angels-rod-stack-steel-2"})
for _, metal in ipairs({"chrome", "manganese"}) do
    local plate, roll = "angels-plate-" .. metal, "angels-roll-" .. metal
    branch({plate, roll}, {plate, plate .. "-2", roll, roll .. "-2"})
end
for _, metal in ipairs({"chrome", "lead", "manganese", "platinum", "tin"}) do
    local powder = "angels-powder-" .. metal
    branch({powder}, {powder})
end

require("removals.legacy-fluid-branches")(branch)
require("removals.legacy-closed-recipes")(branch)
require("removals.legacy-inactive-registries")(branch)

-- Direct references seed a queue. Following each live branch once also
-- handles cycles: a closed ring stays retired until an outside use arrives.
local live = {}
local function protect(owner, consumer)
    if owner and not owner.keep then
        owner.keep = consumer
        live[#live + 1] = owner
    end
end
local function depend(owner, group, consumer)
    if not group then
        protect(owner, consumer)
    else
        -- A link from another retired branch matters only if that branch survives.
        group.requires = group.requires or {}
        group.requires[owner] = consumer
    end
end
local function check(owners, name, group, consumer)
    local owner = owners[name]
    if owner and owner ~= group then depend(owner, group, consumer) end
end
local function check_item(name, group, consumer)
    local owner = item_owner[name]
    if owner and owner ~= group then depend(owner, group, consumer) end
end
local function check_entries(entries, group, consumer)
    if not entries then return end
    for _, entry in ipairs(entries) do
        local name = entry.name or entry[1] or entry.item
        if entry.type == "fluid" then check(fluid_owner, name, group, consumer)
        elseif not entry.type or entry.type == "item" then check_item(name, group, consumer) end
    end
end
local function check_box(box, group, consumer)
    if type(box) == "table" then check(fluid_owner, box.filter, group, consumer) end
end

-- Follow trigger/attack links, not sprite or prototype table walks.
local trigger_fields = {"action", "action_delivery", "source_effects", "target_effects", "ammo_type", "attack_parameters"}
local function check_trigger(trigger, group, consumer)
    if type(trigger) ~= "table" then return end
    check(entity_owner, trigger.projectile, group, consumer)
    check(entity_owner, trigger.entity_name, group, consumer)
    for _, field in ipairs(trigger_fields) do
        local child = trigger[field]
        if child then check_trigger(child, group, consumer) end
    end
    for _, child in ipairs(trigger) do check_trigger(child, group, consumer) end
end

-- A regular recipe will survive this pass. Only branch-owned recipes need
-- their category use decided after the dependency queue has settled.
local empty_categories = {
    ["angels-sintering-2"] = true, ["angels-sintering-3"] = true, ["angels-sintering-5"] = true,
    ["bob-distillery"] = true, ["bob-chemical-furnace"] = true,
}
local empty = {} -- read-only fallback for optional lists
local pure_recycling = require("tweaks.recipe.recycling-categories").pure
for name, recipe in pairs(recipes) do
    local group = recipe_owner[name]
    -- Use the same ownership boundary as the final reverse-recipe rebuild.
    local recycling = mods.recycler and pure_recycling(recipe)
    if not recycling then
        local will_replace_tablet = name == "electronic-circuit" and tablet_branch
        -- The closed circuit recipe reads its old inputs only if the tablet branch stays.
        check_entries(recipe.ingredients, will_replace_tablet or group, name)
        if will_replace_tablet then check_entries(circuit_wood.ingredients, group, name) end
        check_entries(recipe.results, group, name)
        check_item(recipe.result, group, name)
        check_item(recipe.main_product, group, name)
        check(recipe_owner, recipe.recycle_to_ingredients_of, group, name)
    end
    for _, category in ipairs(recipe.categories or empty) do
        if not group and empty_categories[category] then empty_categories[category] = nil end
        if not recycling then check(category_owner, category, group, name) end
    end
end
for name, technology in pairs(raw.technology) do
    local group = technology_owner[name]
    local trigger = technology.research_trigger
    if trigger then
        if trigger.type == "craft-item" or trigger.type == "send-item-to-orbit" then
            check_item(type(trigger.item) == "table" and trigger.item.name or trigger.item, group, name)
        elseif trigger.type == "craft-fluid" then
            check(fluid_owner, trigger.fluid, group, name)
        elseif trigger.type == "mine-entity" or trigger.type == "build-entity" or trigger.type == "capture-spawner" then
            check(entity_owner, trigger.entity, group, name)
            for _, entity in ipairs(trigger.entities or empty) do check(entity_owner, entity, group, name) end
        end
    end
    check_entries(technology.unit and technology.unit.ingredients, group, name)
    for _, prerequisite in ipairs(technology.prerequisites or empty) do check(technology_owner, prerequisite, group, name) end
    for _, effect in ipairs(technology.effects or empty) do
        local owner = effect.recipe and recipe_owner[effect.recipe]
        if owner and owner ~= group and (effect.type ~= "unlock-recipe" or technology.enabled ~= false) then
            local stale = owner.stale_unlock
            if not (stale and effect.type == "unlock-recipe" and stale.technology == name and stale.recipe == effect.recipe) then
                depend(owner, group, name)
            end
        end
    end
end
-- Factoriopedia alternatives use the ID family of their source. A recipe
-- name can also be the name of an unrelated entity or item.
local references = {recipe = recipe_owner, fluid = fluid_owner, technology = technology_owner,
    ["recipe-category"] = category_owner}
for kind in pairs(defines.prototypes.item) do references[kind] = item_owner end
for kind in pairs(defines.prototypes.entity) do references[kind] = entity_owner end
for kind, prototypes in pairs(raw) do
    local owners = references[kind]
    for name, prototype in pairs(prototypes) do
        local group = owners and owners[name]
        if group and ((owners == item_owner and group.item_type ~= kind)
            or (owners == entity_owner and entity_types[name] ~= kind)) then group = nil end
        if has_projectiles then
            if prototype.action then check_trigger(prototype.action, group, name) end
            if prototype.final_action then check_trigger(prototype.final_action, group, name) end
            if prototype.ammo_type then check_trigger(prototype.ammo_type, group, name) end
            if prototype.attack_parameters then check_trigger(prototype.attack_parameters, group, name) end
            if prototype.capsule_action then check_trigger(prototype.capsule_action, group, name) end
            if prototype.created_effect then check_trigger(prototype.created_effect, group, name) end
            if prototype.dying_trigger_effect then check_trigger(prototype.dying_trigger_effect, group, name) end
        end
        check(recipe_owner, prototype.fixed_recipe, group, name)
        check(entity_owner, prototype.place_result, group, name)
        check(entity_owner, prototype.next_upgrade, group, name)
        if owners then check(owners, prototype.factoriopedia_alternative, group, name) end
        check(entity_owner, prototype.deconstruction_alternative, group, name)
        check(entity_owner, prototype.damage_dealer, group, name)
        check_item(prototype.burnt_result, group, name)
        check_item(prototype.spoil_result, group, name)
        if prototype.rocket_launch_products then check_entries(prototype.rocket_launch_products, group, name) end
        for _, category in ipairs(prototype.crafting_categories or empty) do check(category_owner, category, group, name) end
        if kind == "utility-constants" then
            for _, category in ipairs(prototype.factoriopedia_recycling_recipe_categories or empty) do
                check(category_owner, category, group, name)
            end
        end
        if type(prototype.minable) == "table" then
            check_item(prototype.minable.result, group, name)
            check_entries(prototype.minable.results, group, name)
            check(fluid_owner, prototype.minable.required_fluid, group, name)
        end
        check(fluid_owner, prototype.fluid, group, name)
        check_box(prototype.fluid_box, group, name)
        check_box(prototype.input_fluid_box, group, name)
        check_box(prototype.output_fluid_box, group, name)
        if type(prototype.energy_source) == "table" then check_box(prototype.energy_source.fluid_box, group, name) end
        for _, box in ipairs(prototype.fluid_boxes or empty) do check_box(box, group, name) end
        if type(prototype.loot) == "table" then check_entries(prototype.loot, group, name) end
        if type(prototype.placeable_by) == "table" then
            check_item(prototype.placeable_by.item, group, name)
            for _, placement in ipairs(prototype.placeable_by) do check_item(placement.item, group, name) end
        end
    end
end

local head = 1
while head <= #live do
    local required = live[head].requires
    if required then
        for dependency, consumer in pairs(required) do protect(dependency, consumer) end
    end
    head = head + 1
end

local scenario_circuit = tablet_branch and not tablet_branch.keep
if scenario_circuit then
    circuit.ingredients = table.deepcopy(circuit_wood.ingredients)
    circuit.allow_productivity = circuit_wood.allow_productivity
    circuit.hide_from_signal_gui = true
end

local registries = raw["mod-data"] or {}
local fmd = registries["automatic-cursed-fmd"]
local normal_result = registries["ic-normal-result"]
local retired = require("removals.retired-skins")
local deleted_recipes, deleted_items, recycling_source = {}, {}, {}
local recipe_count = 0
for _, group in ipairs(groups) do
    if group.keep then
        local extra = group.extra
        local id = group.items[1] or group.recipes[1] or (extra.fluids or {})[1]
            or (extra.categories or {})[1] or extra.technologies[1]
        log("[legacy-materials] retained " .. id .. ": " .. group.keep)
    else
        for _, name in ipairs(group.items) do
            raw[group.item_type][name] = nil
            deleted_items[#deleted_items + 1] = name
        end
        for _, name in ipairs(group.recipes) do
            -- Self-recycling can read these fields from a hidden homonymous recipe.
            local recipe = recipes[name]
            if recipe.energy_required or recipe.crafting_machine_tint then
                recycling_source[name] = {energy_required = recipe.energy_required, crafting_machine_tint = recipe.crafting_machine_tint}
            end
            recipes[name] = nil
            deleted_recipes[name] = true
            if normal_result then normal_result.data.recipes[name] = nil end
            recipe_count = recipe_count + 1
        end
        for name, kind in pairs(group.entities) do
            retired.remove(kind, name)
            if kind == "mining-drill" and fmd then fmd.data.drills[name] = nil end
        end
        for _, name in ipairs(group.extra.fluids or {}) do raw.fluid[name] = nil end
        for _, name in ipairs(group.extra.categories or {}) do raw["recipe-category"][name] = nil end
        for _, name in ipairs(group.extra.technologies or {}) do raw.technology[name] = nil end
    end
end
if next(deleted_recipes) then
    require("tweaks.technology.unlock-batch").remove_where(function(name) return deleted_recipes[name] end)
end
local electronics = raw.technology["bob-electronics"]
if scenario_circuit and electronics and electronics.enabled == false then
    bobmods.lib.tech.remove_recipe_unlock(electronics.name, "electronic-circuit")
end
for name in pairs(recipe_owner) do
    local recipe = recipes[name]
    if recipe then
        for _, category in ipairs(recipe.categories or empty) do
            if empty_categories[category] then empty_categories[category] = nil end
        end
    end
end
for _, kind in ipairs({"assembling-machine", "furnace", "rocket-silo"}) do
    for _, machine in pairs(raw[kind] or {}) do
        local categories = machine.crafting_categories
        local kept
        for i, name in ipairs(categories or empty) do
            if empty_categories[name] then
                if not kept then
                    kept = {}
                    for j = 1, i - 1 do kept[j] = categories[j] end
                end
            elseif kept then kept[#kept + 1] = name end
        end
        if kept and #kept > 0 then machine.crafting_categories = kept end
    end
end

table.sort(deleted_items)
log("[legacy-materials] removed " .. recipe_count .. " recipes and " .. #deleted_items .. " items: " .. table.concat(deleted_items, ", "))
return recycling_source
