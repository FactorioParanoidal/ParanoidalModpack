require '__mferrari_lib__/stdlib/core'
require '__mferrari_lib__/stdlib/string'
require '__mferrari_lib__/stdlib/table'
Data = {_select_metatable = {}}
local Data = Data

-- Preserve the stdlib's plain hyphen convention for prototype names without
-- double-escaping %- or turning a character class such as [a-z] into [az-].
function Data.name_pattern(value)
    if not value or value == '' then return '.*' end
    if not value:find('-', 1, true) then return value end
    local result, escaped, bracket = {}, false, false
    for char in value:gmatch('.') do
        if escaped then escaped = false
        elseif char == '%' then escaped = true
        elseif char == '[' then bracket = true
        elseif char == ']' then bracket = false
        elseif char == '-' and not bracket then char = '%-' end
        result[#result + 1] = char
    end
    return table.concat(result)
end

local function apply(list, key, value)
    for i = 1, #list do
        local replacement = value
        if type(value) == 'table' then replacement = table.deepcopy(value) end
        list[i][key] = replacement
    end
    return list
end

local selection = {
    __newindex = function(list, key, value)
        if type(key) == 'number' then rawset(list, key, value) else apply(list, key, value) end
    end,
    __index = function(list, key)
        if key == 'apply' then
            return function(k, v, value)
                if k == list then return apply(list, v, value) end
                return apply(list, k, v)
            end
        end
    end,
}
function Data._select_metatable.new() return selection end

--- Select by category pattern and optional name pattern, e.g. recipe:steel.*
function Data.select(pattern)
    fail_if_missing(pattern, 'missing pattern argument')
    local category, name = pattern:match('^([^:]*):?([^:]*)')
    local result = {}
    if category ~= '' then
        local category_pattern, name_pattern = Data.name_pattern(category), Data.name_pattern(name)
        for kind, group in pairs(data.raw) do
            if kind:match(category_pattern) then
                for id, prototype in pairs(group) do
                    if id:match(name_pattern) then result[#result + 1] = prototype end
                end
            end
        end
    end
    return setmetatable(result, selection)
end

return Data
