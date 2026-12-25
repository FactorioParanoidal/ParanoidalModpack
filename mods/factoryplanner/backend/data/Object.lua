---@alias ObjectID integer

---@class Object
---@field id ObjectID
---@field class string
---@field valid boolean
---@field parent Object?
---@field next Object?
---@field previous Object?
---@field pack fun(self, full: boolean): PackedObject
---@field validate fun(self, player: LuaPlayer): boolean
---@field repair fun(self, player: LuaPlayer): boolean

---@class ObjectMethods
local methods = {}

local Object = {}  -- class annotation purposefully not attached
local defer_index = false

-- A preview owns its objects until it is inserted into a district. Keep the existing
-- index readable to the callback, but do not publish partial or abandoned objects.
function Object.try_without_index(callback, ...)
    local previous = defer_index
    defer_index = true
    local ok, result = pcall(callback, ...)
    defer_index = previous
    return ok, result
end

-- Temporary clipboard and dialog objects need IDs, not permanent index entries.
function Object.detached(constructor, ...)
    local ok, result = Object.try_without_index(constructor, ...)
    if not ok then error(result, 0) end
    return result
end

function Object.publish(object)
    if object and OBJECT_INDEX and not defer_index and OBJECT_INDEX[object.id] ~= object then
        object:index()
    end
end

-- Mirror the ownership edges followed by :index(), not references into the
-- surrounding plan, cached solver data, prototypes or a detached clipboard.
local owned = {
    District = {"item_set"}, Factory = {"top_floor"},
    Line = {"recipe", "machine", "beacon"}, Machine = {"fuel", "module_set"},
    Beacon = {"module_set"}
}
function Object.unindex(object)
    if not object or not OBJECT_INDEX or OBJECT_INDEX[object.id] ~= object then return end
    OBJECT_INDEX[object.id] = nil
    local fields = owned[object.class]
    if fields then
        for _, name in ipairs(fields) do
            local child = object[name]
            if child and (not child.parent or child.parent == object) then Object.unindex(child) end
        end
    end
    local child = object.first
    while child and child.parent == object do
        Object.unindex(child)
        child = child.next
    end
end

---@param data table
---@param class string
---@param metatable table
---@return Object
function Object.init(data, class, metatable)
    local object = {
        id = storage.next_object_ID,
        class = class,
        valid = true,
        parent = nil,
        next = nil,
        previous = nil
    }
    for key, value in pairs(data) do object[key] = value end

    setmetatable(object, metatable)
    storage.next_object_ID = storage.next_object_ID + 1

    -- If the index doesn't exist yet, it will be filled in later
    if OBJECT_INDEX and not defer_index then OBJECT_INDEX[object.id] = object end

    return object  ---@as Object
end

---@return ObjectMethods
function Object.methods()
    local output = {}
    for k, v in pairs(methods) do
        output[k] = v
    end
    return output  ---@as ObjectMethods
end


---@alias NeighbourDirection "next" | "previous"

---@class ObjectFilter
---@field id integer?
---@field archived boolean?
---@field valid boolean?
---@field proto FPPrototype?
---@field quality_proto FPQualityPrototype?
---@field category ItemCategory?

local filter_options = {"id", "archived", "valid", "proto", "quality_proto", "category"}

---@param object Object
---@param filter ObjectFilter?
---@return boolean matched
local function match(object, filter)
    if filter == nil then return true end

    for _, option in pairs(filter_options) do
        -- Only match as filtered if object property is explicitly filtered out
        if filter[option] ~= nil and object[option] ~= filter[option] then
            return false
        end
    end

    return true
end


---@protected
---@param new_object Object
---@param relative_object Object?
---@param direction NeighbourDirection?
function methods:_insert(new_object, relative_object, direction)
    if self == new_object or new_object == relative_object then return end
    if OBJECT_INDEX and OBJECT_INDEX[self.id] == self then Object.publish(new_object) end
    new_object.next, new_object.previous = nil, nil

    if self.first == nil then
        self.first = new_object
    else
        if relative_object == nil then  -- no relative object means append
            relative_object, direction = self:_find_last(), "next"
            ---@cast relative_object -nil
            ---@cast direction -nil
        end

        -- Make sure list header is adjusted if necessary
        if direction == "previous" and relative_object.previous == nil then
            self.first = new_object
        end

        -- Don't ask how I got to this, but it checks out
        local other_direction = (direction == "next") and "previous" or "next"
        if relative_object[direction] ~= nil then
            new_object[direction] = relative_object[direction]
            relative_object[direction][other_direction] = new_object
        end

        new_object[other_direction] = relative_object
        relative_object[direction] = new_object
    end
end

---@protected
---@param object Object
function methods:_remove(object)
    local previous, following = object.previous, object.next
    if previous then
        previous.next = following
    else
        self.first = following
    end
    if following then following.previous = previous end
    -- Move and shift retain the parent and hence the published subtree.
    if not object.parent then Object.unindex(object) end
    object.next, object.previous = nil, nil
end

---@protected
---@param object Object
---@param new_object Object
function methods:_replace(object, new_object)
    if object == new_object then return end
    -- A promoted child has already been reparented and must survive the old floor.
    Object.unindex(object)
    new_object.previous, new_object.next = object.previous, object.next
    if object.previous then object.previous.next = new_object else self.first = new_object end
    if object.next then object.next.previous = new_object end
    object.next, object.previous = nil, nil
    if OBJECT_INDEX and OBJECT_INDEX[self.id] == self then Object.publish(new_object) end
end


---@protected
---@param object Object
---@param direction NeighbourDirection
---@param spots integer?
---@param filter ObjectFilter?
function methods:_shift(object, direction, spots, filter)
    spots = spots or 2^53  -- no spots means shift to end
    local spots_moved = 0

    local next_object = object
    while spots_moved < spots and next_object[direction] ~= nil do
        next_object = next_object[direction]
        local matched = match(next_object--[[@cast -nil]], filter)
        if matched then spots_moved = spots_moved + 1 end
    end

    if next_object.id ~= object.id then  -- only move if necessary
        self:_remove(object)
        self:_insert(object, next_object, direction)
    end
end


---@protected
---@param filter ObjectFilter
---@param pivot Object?
---@param direction NeighbourDirection?
---@return Object? object
function methods:_find(filter, pivot, direction)
    local next_object = (not pivot and not direction) and self.first or pivot
    while next_object ~= nil do
        if match(next_object, filter) then return next_object end
        next_object = next_object[direction or "next"]
    end
    return nil
end

---@protected
---@return Object? last_object
function methods:_find_last()
    if not self.first then return nil end
    local last_object = self.first
    while last_object.next ~= nil do
        last_object = last_object.next
    end
    return last_object
end


---@protected
---@param filter ObjectFilter?
---@param pivot Object?
---@param direction NeighbourDirection?
---@return fun(): Object?
function methods:_iterator(filter, pivot, direction)
    local next_object = (not pivot and not direction) and self.first or pivot
    return function()
        while next_object ~= nil do
            local matched = match(next_object, filter)
            local current_object = next_object
            next_object = next_object[direction or "next"]
            if matched then return current_object end
        end
    end
end

---@protected
---@param filter ObjectFilter?
---@param pivot Object?
---@param direction NeighbourDirection?
---@return Object[]
function methods:_as_list(filter, pivot, direction)
    local list = {}
    for object in self:_iterator(filter, pivot, direction) do
        table.insert(list, object)
    end
    return list
end

---@protected
---@param filter ObjectFilter?
---@param pivot Object?
---@param direction NeighbourDirection?
---@return number count
function methods:_count(filter, pivot, direction)
    local count = 0
    for _ in self:_iterator(filter, pivot, direction) do
        count = count + 1
    end
    return count
end


---@protected
---@param comparator function
function methods:_sort(comparator)
    if not self.first or not self.first.next then return end
    local list, positions = {}, {}
    for object in self:_iterator() do
        list[#list + 1] = object
        positions[object] = #list
    end
    -- Existing comparators say when the second object belongs before the
    -- first. Retain insertion order on ties, independent of table.sort stability.
    table.sort(list, function(a, b)
        if comparator(b, a) then return true end
        if comparator(a, b) then return false end
        return positions[a] < positions[b]
    end)
    self.first = list[1]
    for index, object in ipairs(list) do
        object.previous, object.next = list[index - 1], list[index + 1]
    end
end


---@class PackedObject
---@field class string

---@protected
---@param full boolean
---@return PackedObject[] packed_objects
function methods:_pack(full)
    local packed_objects = {}
    for object in self:_iterator() do
        table.insert(packed_objects, object:pack(full))
    end
    return packed_objects
end

---@param packed_objects PackedObject[]
---@param unpacker fun(item: PackedObject): Object
---@param parent Object?
---@return Object? first_object
function Object.unpack(packed_objects, unpacker, parent)
    local first_object = nil ---@type Object?
    local latest_object = nil ---@type Object?

    for _, packed_object in pairs(packed_objects) do
        local object = unpacker(packed_object)
        object.parent = parent

        if not first_object then
            first_object = object
        else
            latest_object--[[@cast -nil]].next = object
            object.previous = latest_object
        end
        latest_object = object
    end
    return first_object
end


---@protected
---@param player LuaPlayer
---@return boolean valid
function methods:_validate(player)
    local valid = true
    for object in self:_iterator() do
        -- Stays true until a single dataset is invalid, then stays false
        valid = object:validate(player) and valid
    end
    return valid
end

---@protected
---@param player LuaPlayer
---@param pivot Object?
function methods:_repair(player, pivot)
    for object in self:_iterator(nil, pivot) do
        if not object.valid and not object:repair(player) then
            local parent = object.parent  ---@as Object & ObjectMethods
            object.parent = nil
            parent:_remove(object)
        end
    end
end

return Object
