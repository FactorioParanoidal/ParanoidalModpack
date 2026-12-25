local Data = require '__mferrari_lib__/stdlib/data/data'
Recipe = {_item_metatable = {}}
local Recipe = Recipe

-- Positional and named ingredient fields are aliases. Preserve additional
-- product fields and don't invent a fixed amount for a ranged product.
local fields = {[1] = 'name', [2] = 'amount', name = 1, amount = 2}
local item_meta = {
    __index = function(item, key)
        local alias = fields[key]
        if not alias then return end
        local value = rawget(item, alias)
        if value == nil and (key == 2 or key == 'amount') and not rawget(item, 'amount_min') and not rawget(item, 'amount_max') then
            return 1
        end
        return value
    end,
    __newindex = function(item, key, value)
        local alias = fields[key]
        if alias and ((type(key) == 'string' and rawget(item, 1) ~= nil) or
            (type(key) == 'number' and rawget(item, 'name') ~= nil)) then key = alias end
        rawset(item, key, value)
    end,
}
function Recipe._item_metatable.new() return item_meta end

local function format(item)
    if type(item) == 'table' and not getmetatable(item) then setmetatable(item, item_meta) end
    return item
end

local function format_list(list)
    if type(list) == 'table' then for _, item in pairs(list) do format(item) end end
end

function Recipe.format_items(recipes)
    recipes = recipes or data.raw.recipe
    for _, recipe in pairs(recipes) do
        format_list(recipe.ingredients)
        format_list(recipe.results)
    end
    return recipes
end

--- recipe-name[:field[:content]], e.g. steel.*:ingredients:iron-plate.
-- The first field is always restricted to recipes, never recipe-category.
function Recipe.select(pattern)
    fail_if_missing(pattern, 'missing pattern argument')
    local recipe_name, field, content = pattern:match('^([^:]*):?([^:]*):?(.*)$')
    local recipes = Data.select('^recipe$:'..recipe_name)
    if field == '' then return Recipe.format_items(recipes) end
    local result = {}
    local match_field, match_name = Data.name_pattern(field), Data.name_pattern(content)
    for _, recipe in ipairs(recipes) do
        for key, entries in pairs(recipe) do
            if type(key) == 'string' and key:match(match_field) and type(entries) == 'table' then
                for _, item in pairs(entries) do
                    if type(item) == 'table' then
                        local name = item.name or item[1]
                        if content == '' or (type(name) == 'string' and name:match(match_name)) then
                            if key == 'ingredients' or key == 'results' then format(item) end
                            result[#result + 1] = item
                        end
                    end
                end
            end
        end
    end
    return setmetatable(result, Data._select_metatable.new(result))
end

return Recipe
