require("__mferrari_lib__.logic")
colors = require("__mferrari_lib__.colors")

function dLog(what) log(serpent.block(what)) end

function make_composite_icon_rb(icon1, tint1, icon2, tint2)
    return {{icon = icon1, icon_size = 64, tint = tint1},
        {icon = icon2, icon_size = 64, tint = tint2, shift = {8, 8}, scale = 0.3}}
end

local function prerequisite_set(name, stop, seen)
    if not name or name == stop or seen[name] then return end
    seen[name] = true
    local tech = data.raw.technology[name]
    if tech and tech.prerequisites then
        for _, parent in ipairs(tech.prerequisites) do prerequisite_set(parent, stop, seen) end
    end
end

-- A replacement may itself be gated by the removed tech. Its own chain
-- must inherit the old parents instead of gaining an edge back to itself.
local function disable(name, replacement)
    local techs = data.raw.technology
    local old = techs[name]
    if not old or name == replacement or (replacement and not techs[replacement]) then return end
    local ancestors = {}
    prerequisite_set(replacement, name, ancestors)
    old.enabled, old.visible_when_disabled = false, false
    for id, tech in pairs(techs) do
        local before = tech.prerequisites
        if id ~= name and before and in_list(before, name) then
            local after, seen = {}, {[id] = true, [name] = true}
            local function append(parent)
                if not seen[parent] then after[#after + 1], seen[parent] = parent, true end
            end
            for _, parent in ipairs(before) do
                if parent ~= name then append(parent)
                elseif replacement and not ancestors[id] then append(replacement)
                elseif old.prerequisites then
                    for _, inherited in ipairs(old.prerequisites) do append(inherited) end
                end
            end
            tech.prerequisites = after
        end
    end
end

function replace_and_disable_technology(from_tech, to_tech)
    if to_tech then disable(from_tech, to_tech) end
end
function disable_tech_and_trim_dependencies(tech_name) disable(tech_name) end

function add_technology_prerequisite(technology, prerequisite)
    local tech = data.raw.technology[technology]
    if not tech or not prerequisite or prerequisite == technology then return end
    tech.prerequisites = tech.prerequisites or {}
    add_list(tech.prerequisites, prerequisite)
end

function remove_technology_prerequisite(technology, prerequisite)
    local tech = data.raw.technology[technology]
    if not (tech and tech.prerequisites) then return end
    for i = #tech.prerequisites, 1, -1 do
        if tech.prerequisites[i] == prerequisite then table.remove(tech.prerequisites, i) end
    end
end

function remove_recipe_unlock(technology, recipe)
    local tech = data.raw.technology[technology]
    if not (tech and tech.effects) then return end
    -- Also remove dangling references after a recipe was deleted.
    for i = #tech.effects, 1, -1 do
        local effect = tech.effects[i]
        if effect.type == "unlock-recipe" and effect.recipe == recipe then table.remove(tech.effects, i) end
    end
end

function add_recipe_unlock(technology, recipe)
    local tech = data.raw.technology[technology]
    if not tech then log("Technology " .. technology .. " does not exist."); return end
    if not data.raw.recipe[recipe] then log("Recipe " .. recipe .. " does not exist."); return end
    tech.effects = tech.effects or {}
    for _, effect in ipairs(tech.effects) do
        if effect.type == "unlock-recipe" and effect.recipe == recipe then return end
    end
    tech.effects[#tech.effects + 1] = {type = "unlock-recipe", recipe = recipe}
end

local function matches(ingredient, selector)
    local name = ingredient.name or ingredient[1]
    if type(selector) == "string" then return name == selector end
    return name == selector.name and (not selector.type or selector.type == (ingredient.type or "item"))
end

function remove_raw_ingredient(raw, selector)
    if not raw then return end
    for i = #raw, 1, -1 do
        if matches(raw[i], selector) then table.remove(raw, i) end
    end
end

function remove_recipe_ingredient(recipe_name, ingredients)
    local recipe = data.raw.recipe[recipe_name]
    if not (recipe and recipe.ingredients) then return end
    if type(ingredients) == "string" or ingredients.name then
        remove_raw_ingredient(recipe.ingredients, ingredients)
    else
        for _, selector in pairs(ingredients) do remove_raw_ingredient(recipe.ingredients, selector) end
    end
end

-- Factorio 2.1: packs can be items, tools or other item subtypes. Trigger
-- technologies have no unit, and may not acquire one via a pack helper.
local function packs(technology)
    local tech = data.raw.technology[technology]
    return tech and tech.unit and tech.unit.ingredients
end

local function adjust(technology, pack, amount)
    local list = packs(technology)
    if not list then return end
    for i, ingredient in ipairs(list) do
        if not pack or matches(ingredient, pack) then
            local key = ingredient.amount ~= nil and "amount" or 2
            local value = pack and amount or ingredient[key] + amount
            if value > 0 and value ~= ingredient[key] then
                local updated = table.deepcopy(ingredient)
                updated[key] = value
                list[i] = updated
            end
        end
    end
end
function update_science_pack_amount(technology, amount) adjust(technology, nil, amount) end
function change_science_pack_amount(technology, pack, amount) adjust(technology, pack, amount) end
function remove_science_pack(technology, pack) remove_raw_ingredient(packs(technology), pack) end

function add_new_science_pack(technology, pack, amount)
    local list = packs(technology)
    if not list then
        if not data.raw.technology[technology] then log("Technology " .. technology .. " does not exist.") end
        return
    end
    for _, ingredient in ipairs(list) do if matches(ingredient, pack) then return end end
    for kind in pairs(defines.prototypes.item) do
        if data.raw[kind] and data.raw[kind][pack] then
            list[#list + 1] = {pack, amount or 1}
            return
        end
    end
    log("Science pack " .. pack .. " does not exist.")
end

local function is_sprite(node)
    return (node.size or node.width and node.height) and (node.filename or node.stripes or node.filenames)
end

local function visit(node, seen, process)
    if seen[node] then return end
    seen[node] = true
    process(node)
    for _, part in pairs(node) do
        if type(part) == "table" then visit(part, seen, process) end
    end
end

function hack_tint(array, tint, check_runtime, only_layer_tint)
    visit(array, {}, function(node)
        if is_sprite(node) and (not check_runtime or node.apply_runtime_tint) and (not only_layer_tint or node.tint) then
            node.tint = tint
            if node.apply_runtime_tint then node.apply_runtime_tint = false end
        end
    end)
end

local function scale_vector(vector, factor)
    if vector.x ~= nil then vector.x, vector.y = vector.x * factor, vector.y * factor
    else vector[1], vector[2] = vector[1] * factor, vector[2] * factor end
end

function hack_scale(array, scale, skip_shift)
    if scale == 1 then return end
    -- Shifts can be shared even by two distinct layers of the same sprite.
    local scaled = {}
    local function vector(v)
        if not v or scaled[v] then return end
        scaled[v] = true
        scale_vector(v, scale)
    end
    visit(array, {}, function(node)
        if is_sprite(node) then
            node.scale = (node.scale or 1) * scale
            if not skip_shift then vector(node.shift) end
        end
        vector(node.source_offset)
        vector(node.projectile_center)
        if node.projectile_creation_distance then node.projectile_creation_distance = node.projectile_creation_distance * scale end
    end)
end

function scale_box(box, scale)
    if not box then return end
    -- Historical API takes twice the desired factor.
    scale_vector(box.left_top or box[1], scale / 2)
    scale_vector(box.right_bottom or box[2], scale / 2)
    return box
end
