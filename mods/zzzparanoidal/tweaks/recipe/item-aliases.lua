-- Each port owns its own phase and retirement policy. Only the substitution
-- of item references is shared. Never rename a recipe ID or a same-named fluid.
local M = {}
local private = require("__boblibrary__/private-list")
local function item_id(row)
    if (row.type or "item") == "item" then return row.name or row[1] or row.item end
end

-- Mining and loot can have separate rolls for the same item. Copy only
-- changed rows, leaving their order, probabilities and quality intact.
function M.rows(rows, aliases)
    local updated
    for i, row in ipairs(rows or {}) do
        local name = aliases[item_id(row)]
        if name then
            updated = updated or private(rows)
            local copy = private(row)
            if row.name then copy.name = name
            elseif row[1] then copy[1] = name
            else copy.item = name end
            updated[i] = copy
        end
    end
    return updated or rows
end

-- Preserve the existing canonical row's position when both names occur.
-- An independent roll, a range, or a different quality stays a separate result.
local function products(rows, aliases)
    local updated = M.rows(rows, aliases)
    if updated == rows then return rows end
    local targets, main = {}, {}
    for i, row in ipairs(rows) do
        local name = item_id(row)
        if aliases[name] then targets[aliases[name]] = true
        elseif name and not main[name] then main[name] = i end
    end
    local skip
    for i, row in ipairs(updated) do
        local name = item_id(row)
        if targets[name] then
            local j = main[name]
            if not j then main[name] = i
            elseif i ~= j then
                local a, b = updated[j], row
                if (a.amount or a[2]) and (b.amount or b[2]) then
                    -- An untyped product here is known to be an item, even if a
                    -- fluid with the same name is also registered.
                    a, b = private(a), private(b)
                    a.type, b.type = "item", "item"
                    local merged = bobmods.lib.item.combine(a, b)
                    if merged then
                        updated[j] = merged
                        skip = skip or {}
                        skip[i] = true
                    end
                end
            end
        end
    end
    if skip then
        local kept = {}
        for i, row in ipairs(updated) do if not skip[i] then kept[#kept + 1] = row end end
        return kept
    end
    return updated
end

-- Prepare the complete group before publishing any changed list. A duplicate
-- ingredient must be combined, never dropped or emitted as a second input.
function M.recipes(recipes, aliases, skip)
    for _, target in pairs(aliases) do
        if not bobmods.lib.item.exists("item", target) then return false, target end
    end
    local pending = {}
    for name, recipe in pairs(recipes) do
        if not skip or not skip(name, recipe) then
            local inputs = M.rows(recipe.ingredients, aliases)
            if inputs ~= recipe.ingredients then
                inputs = bobmods.lib.recipe.prepare_ingredients(inputs)
                if not inputs then return false, name end
            end
            local outputs = products(recipe.results, aliases)
            local result = aliases[recipe.result] or recipe.result
            if inputs ~= recipe.ingredients or outputs ~= recipe.results or result ~= recipe.result then
                local main = recipe.main_product
                if aliases[main] then
                    if recipe.result == main then main = aliases[main]
                    else
                        for _, row in ipairs(recipe.results or {}) do
                            if item_id(row) == main then main = aliases[main]; break end
                        end
                    end
                end
                pending[#pending + 1] = {recipe = recipe, inputs = inputs, outputs = outputs, result = result, main = main}
            end
        end
    end
    for _, change in ipairs(pending) do
        local recipe = change.recipe
        recipe.ingredients, recipe.results = change.inputs, change.outputs
        recipe.result, recipe.main_product = change.result, change.main
    end
    return true
end

-- Retirement is not just a recipe change. A mining or loot row is an
-- independent roll and never shares the recipe merger's sum semantics.
function M.other_products(raw, aliases)
    local function drops(group)
        if not group then return end
        for _, prototype in pairs(group) do
            local mining = prototype.minable
            if type(mining) == "table" then
                local results = M.rows(mining.results, aliases)
                if aliases[mining.result] or results ~= mining.results then
                    local copy = private(mining)
                    copy.result, copy.results = aliases[mining.result] or mining.result, results
                    prototype.minable = copy
                end
            end
            if prototype.loot then prototype.loot = M.rows(prototype.loot, aliases) end
        end
    end
    for kind in pairs(defines.prototypes.entity) do drops(raw[kind]) end
    drops(raw.tile)
    drops(raw["asteroid-chunk"])
    for kind in pairs(defines.prototypes.item) do
        for _, prototype in pairs(raw[kind] or {}) do
            if aliases[prototype.burnt_result] then prototype.burnt_result = aliases[prototype.burnt_result] end
            if aliases[prototype.spoil_result] then prototype.spoil_result = aliases[prototype.spoil_result] end
            if prototype.rocket_launch_products then
                prototype.rocket_launch_products = M.rows(prototype.rocket_launch_products, aliases)
            end
        end
    end
end

function M.triggers(technologies, aliases)
    for _, technology in pairs(technologies) do
        local trigger = technology.research_trigger
        local item = trigger and trigger.item
        local next_name = aliases[type(item) == "table" and item.name or item]
        if next_name then
            local copy = table.deepcopy(trigger)
            if type(item) == "table" then copy.item.name = next_name else copy.item = next_name end
            technology.research_trigger = copy
        end
    end
end

return M
