local import_export = {}

local checker = {}

--- @alias Checkers {[string]:Checker}
--- @alias Checker fun(x): string?

local function is_array(t)
    if type(t) ~= "table" then return false end
    local i = 0
    for _ in pairs(t) do
        i = i + 1
        if t[i] == nil then return false end
    end
    return true
end

-- "migrations" for exported strings from older versions
local migrate = {}
function migrate.v7_3_0_module_config(entry)
    if type(entry) ~= "table" then return "module_config not a table" end
    if not is_array(entry.module_list) then return "module_list not an array" end
    for key, value in ipairs(entry.module_list) do
        if value == false then
            entry.module_list[key] = { count = 1 }
        elseif type(value) ~= "table" then
            return "module_list entry not a table"
        elseif value.count == nil then
            if value.module ~= nil then return "module_list entry has no count" end
            entry.module_list[key] = {
                count = 1,
                module = next(value) and { name = value.name, quality = value.quality } or nil,
            }
        end
    end
end

--- Checks every field passed as defined by checkers param
--- Removed any keys not present in checkers
--- @param table_name string name of the table
--- @param tbl any
--- @param checkers Checkers keys mapped to validator function
--- @return string? error string
local function check_all(table_name, tbl, checkers)
    if type(tbl) ~= "table" then return table_name .. " not a table" end
    for key, check in pairs(checkers) do
        local err = check(tbl[key])
        if err then return key .. " in " .. table_name .. " not valid: " .. err end
    end
    for key, _ in pairs(tbl) do
        -- Remove any keys not wanted by the checkers
        if not checkers[key] then
            tbl[key] = nil
        end
    end
end

--- Run check_all on all elements in the given array
--- @param table_name string name of the table
--- @param arr table checks if it is an array first
--- @param checkers Checkers
--- @return string? error string
local function check_all_in_array(table_name, arr, checkers)
    if not is_array(arr) then return table_name .. " not an array" end
    for i, value in ipairs(arr) do
        local val_name = table_name .. "[" .. i .. "]"
        local err = check_all(val_name, value, checkers)
        if err then return val_name .. " not valid: " .. err end
    end
end

--- Run check on all elements in the given array
--- @param table_name string name of the table
--- @param arr table checks if it is an array first
--- @param check Checker run on every element of the array
--- @return string? error string
local function check_array(table_name, arr, check)
    if not is_array(arr) then return table_name .. " not an array" end
    for i, value in ipairs(arr) do
        local val_name = table_name .. "[" .. i .. "]"
        local err = check(value)
        if err then return val_name .. " not valid: " .. err end
    end
end

--- @param quality string the quality string to check
--- @return string? error string
local function check_quality_valid(quality)
    if quality ~= nil then
        if type(quality) ~= "string" or prototypes.quality[quality] == nil then
            return "not a valid quality: " .. tostring(quality)
        end
    end
end

--- @return string? error string
function checker.preset(preset)
    if type(preset) ~= "table" then
        return "preset not a table"
    end

    if not preset.name then return "preset has no name" end

    return check_all("preset", preset, {
        name = function(x)
            if type(x) ~= "string" then return "name is not a string" end
            if x == "" then return "name is empty" end
        end,
        default = checker.module_config_set,
        use_default = function(x)
            if type(x) ~= "boolean" then return "use_default not a boolean" end
        end,
        rows = checker.rows,
    })
end

--- @return string? error string
function checker.rows(rows)
    return check_all_in_array("rows", rows, {
        target = checker.target_config_set,
        module_configs = checker.module_config_set,
    })
end

--- @return string? error string
function checker.target_config_set(config_set)
    return check_all("config_set", config_set, {
        entities = function(x)
            return check_array("entities", x, function(ent)
                -- TODO instead of failing with a missing prototype, maybe do a clean after and notify of the missing things?
                if type(ent) ~= "string" or not storage.name_to_slot_count[ent] then
                    return "entity not valid: " .. tostring(ent)
                end
            end)
        end,
        recipes = function(x)
            return check_array("recipes", x, checker.recipe_with_quality)
        end,
        slot_count = function(x)
            if x ~= nil and (type(x) ~= "number" or x < math.max(1, storage.min_slot_count) or x % 1 ~= 0
                or x > storage.max_slot_count) then
                return "slot_count out of range"
            end
        end,
        show_details = function(x)
            if x ~= nil and type(x) ~= "boolean" then return "show_details not a boolean" end
        end,
    })
end

--- @return string? error string
function checker.recipe_with_quality(recipe_with_quality)
    local err = check_all("recipe_with_quality", recipe_with_quality, {
        name = function(x)
            if type(x) ~= "string" or prototypes.recipe[x] == nil then
                return "recipe not valid: " .. tostring(x)
            end
        end,
        quality = check_quality_valid,
    })
    if err then return err end
    recipe_with_quality.quality = recipe_with_quality.quality or "normal"
end

--- @return string? error string
function checker.module_config_set(config_set)
    return check_all("config_set", config_set, {
        configs = function(x)
            if type(x) == "table" and not x[1] then return "missing module specification" end
            return check_array("configs", x, checker.module_config)
        end,
    })
end

--- @return string? error string
function checker.module_config(config)
    local err = migrate.v7_3_0_module_config(config)
    if err then return err end
    return check_all("module_config", config, {
        module_list = function(x)
            return check_array("module_list", x, checker.is_module_list_entry)
        end,
    })
end

--- @return string? error string
function checker.is_module_list_entry(item)
    return check_all("module_list_entry", item, {
        count = function(x)
            if type(x) ~= "number" or x < 0 or x % 1 ~= 0 or x > 4294967295 then
                return "not a valid count: " .. tostring(x)
            end
        end,
        module = checker.is_module_definition,
    })
end

--- @return string? error string
function checker.is_module_definition(item)
    if item == nil then return end
    local err = check_all("item_quality_pair", item, {
        name = function(x)
            if type(x) ~= "string" or prototypes.item[x] == nil or prototypes.item[x].type ~= "module" then
                return "not a valid module: " .. tostring(x)
            end
        end,
        quality = check_quality_valid,
    })
    if err then return err end
    item.quality = item.quality or "normal"
end


--- @param string string
--- @return PresetConfig[]|string
--- @nodiscard
function import_export.import_config(string)
    local source = helpers.json_to_table(string)
    if type(source) ~= "table" then
        return "did not parse into a table"
    end

    if not is_array(source) then
        source = { source }
    end

    local err = check_array("", source, checker.preset)

    return err or source
end

return import_export
