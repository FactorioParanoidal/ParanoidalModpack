require '__mferrari_lib__/stdlib/string'
require '__mferrari_lib__/stdlib/table'
Config = {}

local reserved = {}
for char in ([=[`~!@#$%^&*+=|;:/\'",?()[]{}<>]=]):gmatch('.') do reserved[char] = true end

local function parts(path)
    if type(path) ~= 'string' or not path:find('[^.]') then error('путь недопустим', 3) end
    for char in path:gmatch('.') do
        if reserved[char] then error("путь '"..path.."' содержит зарезервированный символ '"..char.."'", 3) end
    end
    return path:split('.')
end

--- Returns a local view of the existing table. Store only the underlying
-- table in storage, never the closure-bearing view.
function Config.new(config_table)
    if config_table == nil then error('Параметр config_table обязателен.', 2) end
    if type(config_table) ~= 'table' then
        error('config_table должен быть таблицей. Передан тип ['..type(config_table)..']', 2)
    end
    if type(config_table.get) == 'function' then error('Объект Config не может управлять другим объектом Config', 2) end
    local view = {}
    local function locate(path, create)
        local keys = parts(path)
        local node = config_table
        for i = 1, #keys - 1 do
            local key = keys[i]
            local child = node[key]
            if type(child) ~= 'table' then
                if not create then return end
                child = {}
                node[key] = child
            end
            node = child
        end
        return node, keys[#keys]
    end

    function view.get(path, default)
        local node, key = locate(path, false)
        if node then
            local value = node[key]
            if type(value) == 'table' then return table.deepcopy(value) end
            if value ~= nil then return value end
        end
        return default
    end

    function view.set(path, value)
        local node, key = locate(path, value ~= nil)
        if not node or (value == nil and node[key] == nil) then return 0 end
        node[key] = value
        return 1
    end

    function view.delete(path) return view.set(path, nil) end

    function view.is_set(path)
        local node, key = locate(path, false)
        return node ~= nil and node[key] ~= nil
    end

    return view
end

return Config
