-- Prototype-derived lookup tables of the defect scheduler, built lazily from `prototypes` and the
-- data-stage classification (mod-data). Deterministic, identical on every peer; not kept in storage:
-- rebuilt after load and reset on a configuration change.
--
-- What a crafting machine can ever need:
--   * roll       - a recipe whose item products are all finished and defect-capable (a defect roll
--                  before quality control 10);
--   * defect in  - a recipe with a finished item ingredient: its recipe quality can be a defect (ruins,
--                  start items, older crafts), the result is capped or reset to standard;
--   * recycling  - a recycler: its recipe follows the inserted item, defective results become standard;
--   * normal result - a recipe of the registry "ic-normal-result": a positive result becomes standard.
-- A machine prototype whose crafting categories (or fixed recipe) contain none of these is never
-- tracked, unless a production mode is set on it.
local eligibility = require("scripts.defects.eligibility")
local classify = require("scripts.defects.classify")
local M = {}

local recipes, categories, machines = {}, {}, {}
-- Factorio 2.1: recipe names per crafting category, built once from LuaRecipePrototype::categories (a
-- recipe may have several categories; the 2.0 code used the "category" recipe filter on the single
-- main category).
local by_category = nil

function M.reset()
    recipes, categories, machines = {}, {}, {}
    by_category = nil
end

local function recipes_of(name)
    if not by_category then
        by_category = {}
        for recipe_name, prototype in pairs(prototypes.recipe) do
            for _, category_name in pairs(prototype.categories) do
                local list = by_category[category_name]
                if not list then
                    list = {}
                    by_category[category_name] = list
                end
                list[recipe_name] = prototype
            end
        end
    end
    return by_category[name] or {}
end

-- Per recipe name: {energy, recycling, any_item, all_finished, exempt, roll, defect_input, normal_result,
-- watched}.
-- watched: the recipe can ever need a decision (see the header).
local function build_recipe(prototype)
    local finished, no_defect = eligibility.finished(), eligibility.no_defect()
    local info = {energy = prototype.energy, recycling = classify.is_recycling(prototype)}
    local any_item, all_finished, exempt = classify.output_flags(prototype.products, finished, no_defect)
    info.any_item, info.all_finished, info.exempt = any_item, all_finished, exempt
    info.roll = all_finished and not exempt and not info.recycling
    -- LuaRecipePrototype.ingredients is materialised by the engine. Read it
    -- only once, including for the thousands of one-item recycling recipes.
    info.defect_input, info.watched_recycling = false, false
    if info.recycling then
        info.watched_recycling = classify.watched_recycling(prototype, finished, no_defect)
    elseif any_item then
        for _, ingredient in pairs(prototype.ingredients) do
            if ingredient.type == "item" and finished[ingredient.name] then
                info.defect_input = true
                break
            end
        end
    end
    info.normal_result = any_item and not info.recycling and eligibility.normal_result()[prototype.name] == true
    info.watched = info.recycling or (any_item and (info.roll or info.defect_input or info.normal_result))
    return info
end

function M.recipe(name)
    local info = recipes[name]
    if info == nil then
        local prototype = prototypes.recipe[name]
        info = prototype and build_recipe(prototype) or false
        recipes[name] = info
    end
    return info or nil
end

-- Keep the registry broad enough for old defective inputs. For idle polling
-- use the fastest ordinary watched craft or defect-capable recycling, not an
-- unrelated fraction-of-a-tick self recipe. Mixed machines need both bounds.
local function category(name)
    local info = categories[name]
    if not info then
        info = {watched = false}
        for recipe_name, prototype in pairs(recipes_of(name)) do
            local recipe = recipes[recipe_name]
            if recipe == nil then
                recipe = build_recipe(prototype)
                recipes[recipe_name] = recipe
            end
            if recipe and recipe.watched then
                info.watched = true
                local energy = recipe.energy
                if energy > 0 and (not recipe.recycling or recipe.watched_recycling)
                    and (not info.min_energy or energy < info.min_energy) then info.min_energy = energy end
            end
        end
        categories[name] = info
    end
    return info
end

-- Per machine prototype name: {relevant, recycler, min_energy, watched_min, emissions}.
-- name: optional, the entity name if already known (no API read on a cache hit).
function M.machine(entity, name)
    name = name or entity.name
    local info = machines[name]
    if not info then
        local prototype = entity.prototype
        info = {relevant = false, recycler = false}
        local kind = prototype.type
        -- Factorio 2.1: fixed_recipe is a LuaRecipePrototype. A fixed assembler
        -- never needs to materialise all recipes of its advertised categories.
        local fixed = (kind == "assembling-machine" or kind == "rocket-silo") and prototype.fixed_recipe
        if fixed then
            local recipe = M.recipe(fixed.name)
            info.relevant = recipe ~= nil and recipe.watched
            info.recycler = recipe ~= nil and recipe.recycling
            info.min_energy = recipe and recipe.energy > 0 and recipe.energy or nil
            info.watched_min = recipe and recipe.watched_recycling and info.min_energy or nil
        else
            for category_name in pairs(prototype.crafting_categories or {}) do
                local data = category(category_name)
                if classify.recycling[category_name] then info.recycler = true end
                if data.watched then info.relevant = true end
                if data.min_energy and (not info.min_energy or data.min_energy < info.min_energy) then
                    info.min_energy = data.min_energy
                end
            end
            if info.recycler then info.watched_min = info.min_energy end
        end
        local source = prototype.electric_energy_source_prototype or prototype.burner_prototype
        info.emissions = source and source.emissions_per_joule or nil
        machines[name] = info
    end
    return info
end

-- Names of every relevant crafting machine prototype (for the surface search at a configuration change).
function M.relevant_names(types)
    local list = {}
    for name, prototype in pairs(prototypes.get_entity_filtered(types)) do
        local info = machines[name]
        if not info then
            -- Same as M.machine without an entity.
            info = M.machine({prototype = prototype}, name)
        end
        if info.relevant then list[#list + 1] = name end
    end
    table.sort(list)
    return list
end

return M
