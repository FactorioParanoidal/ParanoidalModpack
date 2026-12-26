local this = {}
local util = scripts.util
local metatables = scripts.metatables

local type, rawget, pairs, ipairs = type, rawget, pairs, ipairs


function this.on_scripts_initialized()
    require("scripts.helpers.LuaControl")
    require("scripts.helpers.LuaEntity")
    require("scripts.helpers.LuaItemPrototype")
    require("scripts.helpers.LuaPlayer")
    require("scripts.helpers.LuaRecipe")
    require("scripts.helpers.Position")
    require("scripts.helpers.BoundingBox")
end


metatables.helpers = {
    __index = function(t, k)
        return this[k] or rawget(t, "__on")[k]
    end,
    __newindex = function(t, k, v)
        rawget(t, "__on")[k] = v
    end,
    __len = function(t)
        local __on = rawget(t, "__on")
        if type(__on) ~= "userdata" then
            return #__on
        end
        return 0
    end,
}

function this.on(obj) -- wraps object in table with helper methods
    if type(obj) == "table" and (rawget(obj, "__on") ~= nil or rawget(obj, "__mt") == "helpers") then -- also wraps nil
        return metatables.use(obj, "helpers")
    else                                                         -- new metatable
        return metatables.use({ __on = obj }, "helpers")
    end
end
local _ = this.on

function this:toPlain()
    return rawget(self, "__on")
end

local conditions = {
    ["nil"] = function(obj) return obj == nil end,
    ["any"] = function(obj) return obj ~= nil end,
    ["string"] = function(obj) return type(obj) == "string" end,
    ["number"] = function(obj) return type(obj) == "number" end,
    ["table"] = function(obj) return type(obj) == "table" end,
    ["userdata"] = function(obj) return type(obj) == "userdata" end,
    ["empty"] = util.isEmpty,
    ["filled"] = util.isFilled,
    ["valid"] = util.isValid,
    ["valid stack"] = util.isValidStack,
    ["valid player"] = util.isValidPlayer,

    -- Custom type conditions
    ["crafting machine"] = util.isCraftingMachine,
    -- Factorio 2.1: fuel_categories (nil when empty) replaces fuel_category on item prototypes.
    ["fuel"] = function(obj)
        if obj.object_name == "LuaItemStack" then return obj.prototype.fuel_categories ~= nil end
        return obj.object_name == "LuaItemPrototype" and obj.fuel_categories ~= nil
    end,
    ["ammo"] = function(obj) return obj.type == "ammo" end,
}

local function applyNot(notModeActive, value)
    if notModeActive then
        return not value
    else
        return value
    end
end

function this:is(...)
    local isargs = {...}
    local obj = rawget(self, "__on")
    local notModeActive = false
    local result = true

    for __,condition in ipairs(isargs) do

        if condition == "not" then
            notModeActive = not notModeActive                -- toggle notModeActive

        else
            if type(condition) == "table" then               -- custom field check
                local value = obj
                for __,key in ipairs(condition) do
                    value = value[key]
                end

                local nested = condition.is
                local negate = nested == nil
                if negate then nested = condition.isnot end
                if nested ~= nil then
                    if type(nested) == "table" then
                        value = _(value):is(unpack(nested))
                    else
                        value = _(value):is(nested)
                    end
                    if negate then value = not value end
                end

                result = result and applyNot(notModeActive, value)

            elseif type(condition) == "function" then -- custom function
                result = result and applyNot(notModeActive, condition(obj))

            elseif conditions[condition] then       -- normal condition check
                result = result and applyNot(notModeActive, conditions[condition](obj))

            else                                    -- direct value check
                result = result and applyNot(notModeActive, obj == condition)
            end
            notModeActive = false

            -- early return if condition unmet
           if not result then return result end
        end
    end

    return result
end

function this:isnot(...)
    return not self:is(...)
end

function this:has(condition, ...)
    return self:is({is=condition, ...})
end

function this:hasnot(condition, ...)
    return self:isnot({is=condition, ...})
end

function this:each(func)
    local obj = rawget(self, "__on")
    local iter = metatables.uses(obj, "entityAsIndex") and util.epairs or pairs

    for k,v in iter(obj) do
        func(k, v)
    end

    return self
end

-- epairs returns a single stored value (an entity or marker); pairs can return false.
local function entry(k, v)
    if v == nil then return k end
    return v
end

local function filter(self, mode, negate, ...)
    local args = {...}
    local callback
    if #args > 1 and type(args[#args]) == "function" then
        callback = args[#args]
        args[#args] = nil
    end
    local obj = rawget(self, "__on")
    local iter = metatables.uses(obj, "entityAsIndex") and util.epairs or pairs
    local result
    if not callback then result = {} end
    for k, v in iter(obj) do
        local candidate = k
        if mode == "value" then candidate = entry(k, v)
        elseif mode == "pair" then candidate = {k, v} end
        local match = _(candidate):is(unpack(args))
        if negate then match = not match end
        if match then
            if callback then callback(k, v)
            elseif v == nil then result[#result + 1] = k
            else result[k] = v end
        end
    end
    if callback then return self end
    return _(result)
end

function this:where(...)      return filter(self, "value", false, ...) end
function this:unless(...)     return filter(self, "value", true, ...) end
function this:wherekey(...)   return filter(self, "key", false, ...) end
function this:unlesskey(...)  return filter(self, "key", true, ...) end
function this:wherepair(...)  return filter(self, "pair", false, ...) end
function this:unlesspair(...) return filter(self, "pair", true, ...) end

function this:wherehas(condition, ...)
    local args = {...}
    local count = #args
    local func = args[count]
    args.is = condition

    if count > 1 and type(func) == "function" then
        args[count] = nil
        return self:where(args, func) 
    else
        return self:where(args) 
    end
end

function this:unlesshas(condition, ...)
    local args = {...}
    local count = #args
    local func = args[count]
    args.is = condition

    if count > 1 and type(func) == "function" then
        args[count] = nil
        return self:unless(args, func) 
    else
        return self:unless(args) 
    end
end

function this:contains(value) -- table contains value
    local obj = rawget(self, "__on")
    local iter = metatables.uses(obj, "entityAsIndex") and util.epairs or pairs

    for k,v in iter(obj) do
        if entry(k, v) == value then
            return true
        end
    end

    return false
end

function this:set(values)
    local obj = rawget(self, "__on")
    values = rawget(values, "__on") or values

    for k,v in pairs(values) do
        obj[k] = v    
    end

    return self
end

function this:map(func)
    local obj = rawget(self, "__on")
    local iter = metatables.uses(obj, "entityAsIndex") and util.epairs or pairs
    local result = {}

    for k,v in iter(obj) do
        local k2,v2 = func(k,v)
        if k2 == nil then
            result[#result + 1] = v2
        else
            result[k2] = v2
        end
    end

    return _(result)
end

function this:toArray()
    return self:map(function(k,v)
        return nil, entry(k, v)
    end)
end

function this:keys()
    return self:map(function(k)
        return nil, k
    end)
end

function this:sort(...)
    local obj = rawget(self, "__on")

    table.sort(obj, ...)

    return self
end

function this:sum(key)
    local obj = rawget(self, "__on")
    local iter = metatables.uses(obj, "entityAsIndex") and util.epairs or pairs
    local result = 0

    if type(key) == "function" then
        for k,v in iter(obj) do
            result = result + key(k,v)
        end
        
    else
        for k,v in iter(obj) do
            result = result + entry(k, v)[key]
        end
    end

    return result
end

function this:groupBy(key)
    local obj = rawget(self, "__on")
    local iter = metatables.uses(obj, "entityAsIndex") and util.epairs or pairs
    local result = {}

    local byFunction = type(key) == "function"
    for k, v in iter(obj) do
        local item = entry(k, v)
        local value
        if byFunction then value = key(k, v) else value = item[key] end
        if value ~= nil then
            local group = result[value]
            if not group then group = {}; result[value] = group end
            if v == nil or type(k) == "number" then group[#group + 1] = item
            else group[k] = item end
        end
    end
    
    return _(result)
end

return this