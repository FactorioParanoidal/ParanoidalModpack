--- Plain substring helpers. Pattern matching is opt-in for split only.
function string.trim(value)
    local first = value:find('%S')
    if not first then return '' end
    local last = value:match('.*()%S')
    return value:sub(first, last)
end

function string.starts_with(value, prefix)
    return value:sub(1, #prefix) == prefix
end

function string.ends_with(value, suffix)
    return #suffix == 0 or value:sub(-#suffix) == suffix
end

function string.contains(value, part)
    return value ~= nil and value:find(part, 1, true) ~= nil
end

function string.is_empty(value) return value == nil or value == '' end

--- Empty fields are omitted. Keep the start of the field separate from the
-- search cursor: a zero-width pattern has to advance without eating a byte.
function string.split(value, separator, pattern)
    if not separator or separator == '' then separator = '.' end
    local fields, start, cursor = {}, 1, 1
    while cursor <= #value + 1 do
        local first, last = value:find(separator, cursor, not pattern)
        if not first then break end
        if first > start then fields[#fields + 1] = value:sub(start, first - 1) end
        start = last + 1
        cursor = math.max(start, first + 1)
    end
    if start <= #value then fields[#fields + 1] = value:sub(start) end
    return fields
end

return string
