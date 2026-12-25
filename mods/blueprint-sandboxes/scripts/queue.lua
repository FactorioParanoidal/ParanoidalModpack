-- Persistent FIFO of entity requests. Slot keys outlive invalidated handles;
-- old queues without an index drain through the same pop path.
local Queue = {}

function Queue.New()
    return { first = 0, last = -1, slots = {}, keys = {} }
end

local function identity(entity)
    local unit = entity.unit_number
    if unit then return unit end
    local p = entity.position
    return entity.surface_index .. ":" .. p.x .. ":" .. p.y .. ":" .. entity.name
end

-- A handle can survive a transfer or a move between labs. The old slot
-- must neither suppress the new order nor dispatch it under new ownership.
local function matches(list, i, value, owner)
    if list[i] ~= value then return false end
    local recorded = list.owners and list.owners[i]
    if not recorded then return true end -- legacy FIFO without ownership data
    local surface = list.surfaces and list.surfaces[i]
    local epoch = list.epochs and list.epochs[i]
    return recorded == owner and epoch == recorded.orderEpoch and (not surface or surface == value.surface)
end

local function contains(list, key, value, owner)
    local slot = list.slots[key]
    if not slot then return false end
    if type(slot) == "number" then return matches(list, slot, value, owner) end
    for i in pairs(slot) do
        if matches(list, i, value, owner) then return true end
    end
    return false
end

function Queue.Contains(list, value, owner)
    return list.slots ~= nil and contains(list, identity(value), value, owner)
end

function Queue.Push(list, value, owner)
    if not value.valid then return end
    if not list.slots then list.slots, list.keys = {}, {} end
    local key = identity(value)
    if contains(list, key, value, owner) then return end
    -- A new entity may occupy an invalid one's cell before its old request is popped.
    -- Never discard distinct proxies merely because they share a position.
    local last = list.last + 1
    list.last, list[last] = last, value
    list.keys[last] = key
    if owner then
        -- Keep a reference to the registration, not a surface name. A rename
        -- is harmless; a reused name or a different factory exit is not.
        list.owners = list.owners or {}
        list.surfaces = list.surfaces or {}
        list.epochs = list.epochs or {}
        list.owners[last], list.surfaces[last], list.epochs[last] = owner, value.surface, owner.orderEpoch
    end
    local slot = list.slots[key]
    if not slot then
        list.slots[key] = last
    elseif type(slot) == "number" then
        list.slots[key] = {[slot] = true, [last] = true}
    else
        slot[last] = true
    end
end

function Queue.Pop(list)
    local first = list.first
    if first > list.last then return nil end
    local value = list[first]
    local owner = list.owners and list.owners[first]
    if not (value and value.valid and matches(list, first, value, owner)) then value, owner = nil, nil end
    if list.owners then list.owners[first] = nil end
    if list.surfaces then list.surfaces[first] = nil end
    if list.epochs then list.epochs[first] = nil end
    list[first] = nil
    if list.keys then
        local key = list.keys[first]
        list.keys[first] = nil
        local slot = key and list.slots[key]
        if slot == first then
            list.slots[key] = nil
        elseif type(slot) == "table" then
            slot[first] = nil
            local remaining = next(slot)
            if not remaining or not next(slot, remaining) then list.slots[key] = remaining end
        end
    end
    list.first = first + 1
    if list.first > list.last then list.first, list.last = 0, -1 end
    return value, owner
end

function Queue.Size(list)
    return list.last - list.first + 1
end

return Queue
