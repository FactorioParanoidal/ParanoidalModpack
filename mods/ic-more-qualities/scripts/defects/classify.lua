-- Data-stage classification of finished products. Pure function over data.raw:
-- used by data-final-fixes, stored in a mod-data prototype and read at runtime.
local M = {}

M.item_types = {
    "item", "ammo", "armor", "capsule", "gun", "item-with-entity-data", "item-with-inventory",
    "item-with-label", "item-with-tags", "module", "rail-planner", "repair-tool", "selection-tool",
    "blueprint", "blueprint-book", "copy-paste-tool", "deconstruction-item", "upgrade-item",
    "spidertron-remote", "tool", "space-platform-starter-pack",
}
M.modes = {materials = true, ["intermediate-ingredients"] = true, ["all-ingredients"] = true}
M.recycling = {recycling = true, ["recycling-or-hand-crafting"] = true}

-- Factorio 2.1: a recipe has a list of categories (`categories`, default {"crafting"}); the 2.0
-- `category`/`additional_categories` were removed. Data stage (prototype table) and runtime
-- (LuaRecipePrototype) alike.
local default_categories = {"crafting"}
function M.categories(recipe)
    return recipe.categories or default_categories
end

-- True when any category of the recipe is a recycling category (exact names of M.recycling).
function M.is_recycling(recipe)
    for _, category in pairs(M.categories(recipe)) do
        if M.recycling[category] then return true end
    end
    return false
end

-- Items whose every recipe except recycling is in `recipes` (the registry "ic-normal-result"): {name = true}.
-- Such an item is always standard by design; the control post does not upgrade it either (user decision
-- 2026-11-05). An item with any other producing recipe is left out.
function M.always_normal_items(raw, recipes)
    local all_normal = {}
    for name, recipe in pairs(raw.recipe or {}) do
        if not M.is_recycling(recipe) then
            local normal = recipes[name] == true
            for _, result in pairs(recipe.results or {}) do
                if (result.type or "item") == "item" and result.name then
                    all_normal[result.name] = normal and all_normal[result.name] ~= false
                end
            end
        end
    end
    local items = {}
    for name, value in pairs(all_normal) do
        if value then items[name] = true end
    end
    return items
end

-- True when any category of the recipe is in `set` or contains the plain text `fragment`.
function M.has_category(recipe, set, fragment)
    for _, category in pairs(M.categories(recipe)) do
        if (set and set[category]) or (fragment and category:find(fragment, 1, true)) then return true end
    end
    return false
end

-- True for a recycling recipe with an item ingredient that can be defective (finished, not exempt).
-- Data stage (prototype table) and runtime (LuaRecipePrototype) alike.
function M.watched_recycling(recipe, finished, no_defect)
    if not M.is_recycling(recipe) then return false end
    for _, ingredient in pairs(recipe.ingredients or {}) do
        local name = type(ingredient) == "table" and (ingredient.name or ingredient[1])
        if name and (ingredient.type or "item") == "item" and finished[name] and not no_defect[name] then
            return true
        end
    end
    return false
end
local usable = {ammo = true, armor = true, gun = true, capsule = true, module = true, ["repair-tool"] = true}
local pipe_entities = {pipe = true, ["pipe-to-ground"] = true}

-- Flow Control cursor fittings (R on an ordinary pipe, mod-data "flow-control-cursor"): hidden storage-tank
-- aliases that carry the pipe's item and quality 1:1, so they are materials like the pipe itself.
local function pipe_aliases(raw)
    local out = {}
    local registry = raw["mod-data"] and raw["mod-data"]["flow-control-cursor"]
    local items = registry and type(registry.data) == "table" and registry.data.items
    for name, info in pairs(type(items) == "table" and items or {}) do
        if type(info) == "table" and info.shape ~= 0 then out[name] = true end
    end
    return out
end

-- Accept long and old short forms while walking intermediate Lua tables.
local function entries(list)
    local out = {}
    for _, e in pairs(list or {}) do
        if type(e) == "table" then
            local name = e.name or e[1]
            if type(name) == "string" then out[#out + 1] = {type = e.type or "item", name = name} end
        end
    end
    return out
end

function M.products(recipe)
    local list = recipe.results
    if not list and recipe.result then list = {{type = "item", name = recipe.result}} end
    return entries(list)
end

function M.ingredients(recipe)
    return entries(recipe.ingredients)
end

local function add_minable(minable, out)
    if type(minable) ~= "table" then return end
    if type(minable.result) == "string" then out[minable.result] = true end
    for _, product in ipairs(entries(minable.results)) do
        if product.type == "item" then out[product.name] = true end
    end
end

-- Returns finished = {name = true}, reasons = {name = reason} for excluded items.
function M.classify(raw, mode)
    mode = mode or "materials"
    assert(M.modes[mode], "Неизвестный режим ингредиентов дефекта: " .. tostring(mode))
    local raw_items = {wood = true, coal = true, stone = true}
    for _, kind in ipairs({"resource", "tree", "fish"}) do
        for _, entity in pairs(raw[kind] or {}) do add_minable(entity.minable, raw_items) end
    end
    for _, entity in pairs(raw["simple-entity"] or {}) do
        if entity.count_as_rock_for_filtered_deconstruction then add_minable(entity.minable, raw_items) end
    end
    local science = {}
    for _, lab in pairs(raw.lab or {}) do
        for _, name in pairs(lab.inputs or {}) do science[name] = true end
    end
    local pipes = {}
    for kind in pairs(pipe_entities) do
        for name in pairs(raw[kind] or {}) do pipes[name] = true end
    end
    local aliases = pipe_aliases(raw)

    local finished, reasons = {}, {}
    for _, kind in ipairs(M.item_types) do
        for name, item in pairs(raw[kind] or {}) do
            if raw_items[name] then reasons[name] = "raw"
            elseif item.parameter then reasons[name] = "parameter"
            elseif science[name] then finished[name] = true
            -- User decision: pipes, bricks/concrete/landfill (tiles) and rails are materials.
            elseif item.place_as_tile then reasons[name] = "material-tile"
            elseif kind == "rail-planner" then reasons[name] = "material-rail"
            elseif (item.place_result and pipes[item.place_result]) or aliases[name] then reasons[name] = "material-pipe"
            elseif usable[kind] or item.place_result or item.place_as_equipment_result then
                finished[name] = true
            end
        end
    end
    if mode == "materials" then return finished, reasons end

    -- A recipe of quality Q requires every ingredient at Q. A finished item that
    -- feeds a white (intermediate) product or a science pack must stay white,
    -- otherwise its defective copies block that recipe. Iterate to a fixpoint:
    -- excluding a product can make its own finished ingredients blocking too.
    local waiting, queue = {}, {}
    local function exclude_inputs(recipe)
        for _, ingredient in ipairs(M.ingredients(recipe)) do
            local name = ingredient.name
            if ingredient.type == "item" and finished[name] then
                finished[name], reasons[name] = nil, "ingredient"
                if mode ~= "all-ingredients" then queue[#queue + 1] = name end
            end
        end
    end
    for _, recipe in pairs(raw.recipe or {}) do
        if not M.is_recycling(recipe) then
            local consumer = mode == "all-ingredients"
            local products
            if not consumer then
                products = M.products(recipe)
                for _, p in ipairs(products) do
                    if p.type == "item" and (not finished[p.name] or science[p.name]) then consumer = true; break end
                end
            end
            if consumer then
                exclude_inputs(recipe)
            else
                for _, p in ipairs(products) do
                    if p.type == "item" then
                        local list = waiting[p.name]
                        if not list then list = {}; waiting[p.name] = list end
                        list[#list + 1] = recipe
                    end
                end
            end
        end
    end
    local done, i = {}, 1
    while i <= #queue do
        local name = queue[i]
        for _, recipe in ipairs(waiting[name] or {}) do
            if not done[recipe] then done[recipe] = true; exclude_inputs(recipe) end
        end
        waiting[name] = nil
        i = i + 1
    end
    return finished, reasons
end

-- True when a recipe may receive native positive quality: every item product finished.
function M.quality_allowed(recipe, finished)
    local any = false
    for _, product in ipairs(M.products(recipe)) do
        if product.type == "item" then
            any = true
            if not finished[product.name] then return false end
        end
    end
    return any
end

return M
