-- Remote consumers use the original {item, entity} values. Placement prices
-- are read separately from the active prototypes, not stored in remote data.
local stock = require("lib.stock")
local lookup = {}

local function valid(name, entry)
    if type(name) ~= "string" or type(entry) ~= "table" or type(entry.item) ~= "string"
        or type(entry.entity) ~= "string" then return false end
    local underground, pipe = prototypes.entity[name], prototypes.entity[entry.entity]
    return underground and underground.type == "pipe-to-ground" and pipe and pipe.type == "pipe"
        and prototypes.item[entry.item] and stock.price(pipe, entry.item) ~= nil
end

local function validate(entries)
    if type(entries) ~= "table" then error("Ожидалась таблица соответствий подземных труб") end
    local result = {}
    for name, entry in pairs(entries) do
        if not valid(name, entry) then
            error("Недопустимое соответствие подземной трубы: " .. tostring(name) .. " -> " .. serpent.line(entry))
        end
        result[name] = {item = entry.item, entity = entry.entity}
    end
    return result
end

function lookup.rebuild()
    local old_inferred = storage.inferred_pipes or {}
    local entries, inferred, rank = {}, {}, {}
    for name, entry in pairs(storage.pipe_lookup or {}) do
        -- Keep valid overrides and legacy choices of unknown provenance.
        if not old_inferred[name] and valid(name, entry) then
            entries[name] = {item = entry.item, entity = entry.entity}
        end
    end
    local recipes = prototypes.get_recipe_filtered{
        {filter = "has-product-item", elem_filters = {{filter = "place-result", elem_filters = {{filter = "type", type = "pipe-to-ground"}}}}},
        {mode = "and", filter = "has-ingredient-item", elem_filters = {{filter = "place-result", elem_filters = {{filter = "type", type = "pipe"}}}}},
    }
    for _, recipe in pairs(recipes) do
        local candidate
        for _, ingredient in ipairs(recipe.ingredients) do
            local item = ingredient.type == "item" and prototypes.item[ingredient.name]
            local pipe = item and item.place_result
            if pipe and pipe.type == "pipe" and stock.price(pipe, ingredient.name) then
                candidate = {item = ingredient.name, entity = pipe.name}
                break
            end
        end
        if candidate then
            for _, product in ipairs(recipe.products) do
                local item = product.type == "item" and prototypes.item[product.name]
                local endpoint = item and item.place_result
                if endpoint and endpoint.type == "pipe-to-ground" then
                    local name = endpoint.name
                    -- Prefer the ordinary, named recipe to hidden conversion recipes.
                    -- Preserve the previous first-match rule for equally good choices.
                    local priority = (recipe.hidden and 0 or 2) + (recipe.name == product.name and 1 or 0)
                    if not entries[name] or (inferred[name] and priority > rank[name]) then
                        entries[name] = {item = candidate.item, entity = candidate.entity}
                        inferred[name], rank[name] = true, priority
                    end
                end
            end
        end
    end
    storage.tile_lookup, storage.pipe_lookup, storage.inferred_pipes = {}, entries, inferred
end

remote.add_interface("automatic-underground-pipe-connectors", {
    get_undergrounds = function() return storage.pipe_lookup or {} end,
    set_undergrounds = function(entries)
        storage.pipe_lookup = validate(entries)
        storage.inferred_pipes = {}
    end,
    add_undergrounds = function(entries)
        local checked = validate(entries)
        storage.pipe_lookup = storage.pipe_lookup or {}
        storage.inferred_pipes = storage.inferred_pipes or {}
        for name, entry in pairs(checked) do
            storage.pipe_lookup[name], storage.inferred_pipes[name] = entry, nil
        end
    end,
    remove_undergrounds = function(names)
        if type(names) ~= "table" then error("Ожидался список подземных труб") end
        for _, name in pairs(names) do
            if type(name) ~= "string" then error("Ожидалось имя подземной трубы") end
        end
        for _, name in pairs(names) do
            if storage.pipe_lookup then storage.pipe_lookup[name] = nil end
            if storage.inferred_pipes then storage.inferred_pipes[name] = nil end
        end
    end,
})

return lookup
