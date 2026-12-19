--- Embedded stdlib. Keep the public functions without replacing Factorio's
-- own cycle-aware table.deepcopy (also used by util.copy).
if not table.deepcopy then require('util') end

function table.map(input, fn, ...)
    local output = {}
    for key, value in pairs(input) do output[key] = fn(value, key, ...) end
    return output
end

-- Only dense sequences may be compacted without losing arbitrary keys.
local function array_length(input)
    local length = #input
    if length == 0 then return end
    local count = 0
    for key in pairs(input) do
        if type(key) ~= 'number' or key < 1 or key > length or key % 1 ~= 0 then return end
        count = count + 1
    end
    if count == length then return length end
end

function table.filter(input, predicate, ...)
    local result = {}
    local length = array_length(input)
    if length then
        for i = 1, length do
            local value = input[i]
            if predicate(value, i, ...) then result[#result + 1] = value end
        end
    else
        for key, value in pairs(input) do
            if predicate(value, key, ...) then result[key] = value end
        end
    end
    return result
end

function table.find(input, predicate, ...)
    for key, value in pairs(input) do
        if predicate(value, key, ...) then return value, key end
    end
end

function table.any(input, predicate, ...)
    return table.find(input, predicate, ...) ~= nil
end

function table.each(input, fn, ...)
    for key, value in pairs(input) do if fn(value, key, ...) then break end end
    return input
end

--- Flatten nested arrays into one buffer. Shared arrays are expanded at each
-- occurrence; associative tables, empty tables and cycles remain values.
function table.flatten(input, level)
    local output, active = {}, {}
    local function append(list, depth)
        active[list] = true
        for i = 1, #list do
            local item = list[i]
            if type(item) == 'table' and (not level or depth < level) and not active[item] and array_length(item) then
                append(item, depth + 1)
            else
                output[#output + 1] = item
            end
        end
        active[list] = nil
    end
    append(input, 0)
    return output
end

function table.first(input) return input[1] end
function table.last(input)
    local size = #input
    if size > 0 then return input[size] end
end

function table.min(input)
    local value = input[1]
    for i = 2, #input do if input[i] < value then value = input[i] end end
    return value
end

function table.max(input)
    local value = input[1]
    for i = 2, #input do if input[i] > value then value = input[i] end end
    return value
end

function table.sum(input)
    local value = 0
    for _, number in pairs(input) do value = value + number end
    return value
end

function table.avg(input)
    local count = #input
    if count > 0 then return table.sum(input) / count end
end

function table.merge(target, source, concatenate)
    if not source then return target end
    if concatenate then
        local base = #target
        -- Capture the upper bound before writing, including merge(a, a, true).
        for i = 1, #source do target[base + i] = source[i] end
    else
        for key, value in pairs(source) do target[key] = value end
    end
    return target
end

-- Do not order tables or objects by address; non-scalar values are equivalent
-- within their type, which also keeps the comparator strict for booleans.
local function less(a, b)
    local left, right = type(a), type(b)
    if left ~= right then
        if left == 'number' then return true end
        if right == 'number' then return false end
        return left < right
    end
    if left == 'number' or left == 'string' then return a < b end
    return left == 'boolean' and not a and b
end

local function collect(input, keys, sorted, as_string)
    local result = {}
    if not input then return result end
    for key, value in pairs(input) do
        if keys then value = key end
        result[#result + 1] = as_string and tostring(value) or value
    end
    if sorted then table.sort(result, less) end
    return result
end

function table.values(input, sorted, as_string) return collect(input, false, sorted, as_string) end
function table.keys(input, sorted, as_string) return collect(input, true, sorted, as_string) end

function table.remove_keys(input, keys)
    for i = 1, #keys do input[keys[i]] = nil end
    return input
end

return table
