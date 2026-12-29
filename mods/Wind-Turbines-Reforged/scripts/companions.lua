-- Hidden helpers belong to the turbine at their exact centre. Their own
-- quality does not scale the fixed wire reach or the collision footprint.
local tiers = require('tiers')
local M = {names = {}, owners = {}}
for name, tier in pairs(tiers) do
    M.names[#M.names + 1] = tier.pole
    M.names[#M.names + 1] = tier.base
    M.owners[tier.pole], M.owners[tier.base] = name, name
end

local function same(a, b) return a.x == b.x and a.y == b.y end

local function at(surface, name, position)
    for _, entity in ipairs(surface.find_entities_filtered{name = name, position = position, radius = 0.1}) do
        if entity.valid and same(entity.position, position) then return entity end
    end
end

-- During configuration a single surface query replaces two searches per
-- turbine plus one reverse lookup per helper. Unclaimed results are orphans.
function M.index(surface)
    local index = {parts = {}}
    for _, part in ipairs(surface.find_entities_filtered{name = M.names}) do
        local name, point = part.name, part.position
        local xs = index.parts[name]
        if not xs then xs = {}; index.parts[name] = xs end
        local ys = xs[point.x]
        if not ys then ys = {}; xs[point.x] = ys end
        local first = ys[point.y]
        if not first then
            ys[point.y] = part
        else
            -- Local to this rebuild. Only stacked helpers need a list; use the
            -- exact first reference from the index, not a second entity lookup.
            index.extra = index.extra or {}
            local extra = index.extra[first]
            if not extra then extra = {}; index.extra[first] = extra end
            extra[#extra + 1] = part
        end
    end
    return index
end

local function take(index, name, position)
    local xs = index.parts[name]
    local ys = xs and xs[position.x]
    local first = ys and ys[position.y]
    if not first then return end
    local extra = index.extra and index.extra[first]
    if extra and extra[1] then return table.remove(extra) end
    ys[position.y] = nil
    return first
end

function M.discard_orphans(index)
    for _, xs in pairs(index.parts) do
        for _, ys in pairs(xs) do
            for _, first in pairs(ys) do
                local extra = index.extra and index.extra[first]
                if first.valid then first.destroy() end
                if extra then
                    for _, part in ipairs(extra) do if part.valid then part.destroy() end end
                end
            end
        end
    end
end

local function acquire(record, name, index)
    local entity
    if index then entity = take(index, name, record.position)
    else entity = at(record.surface, name, record.position) end
    local force = record.entity.force
    if not entity then
        entity = record.surface.create_entity{name = name, force = force, position = record.position}
    end
    if entity then
        if entity.force ~= force then entity.force = force end
        entity.destructible = false
    end
    return entity
end

function M.ensure(record, index)
    local tier = tiers[record.name]
    if not (record.pole and record.pole.valid) then record.pole = acquire(record, tier.pole, index) end
    -- Older saves kept just the registration; adopt the actual base once.
    if not (record.base and record.base.valid) then
        record.base = acquire(record, tier.base, index)
        record.base_registration = nil
    end
    if record.base and not record.base_registration then
        storage.base_owners = storage.base_owners or {}
        local id = script.register_on_object_destroyed(record.base)
        storage.base_owners[id], record.base_registration = record, id
    end
    local force = record.entity.force
    if record.pole and record.pole.force ~= force then record.pole.force = force end
    if record.base and record.base.force ~= force then record.base.force = force end
    record.force_index = force.index
end

function M.base_removed(id)
    local owners = storage.base_owners
    local record = owners and owners[id]
    if not record then return false end
    owners[id] = nil
    if record.base_registration == id then record.base_registration, record.base = nil, nil end
    return true
end

function M.release(record)
    local id = record.base_registration
    if id and storage.base_owners and storage.base_owners[id] == record then storage.base_owners[id] = nil end
    local surface, position = record.surface, record.position
    if surface.valid and not at(surface, record.name, position) then
        local tier = tiers[record.name]
        for _, role in ipairs({'pole', 'base'}) do
            local part = record[role]
            if not (part and part.valid) then part = at(surface, tier[role], position) end
            if part and part.valid and part.surface == surface and same(part.position, position) then part.destroy() end
        end
    end
    record.pole, record.base, record.base_registration = nil, nil, nil
end

function M.relocate(record)
    local turbine = record.entity
    local position = turbine.position
    if turbine.surface == record.surface and same(position, record.position) then return end
    -- Recreate the hidden pole at the destination so automatic copper wires
    -- are chosen from the new neighbourhood, not stretched from the old one.
    M.release(record)
    record.surface, record.position = turbine.surface, position
    M.ensure(record)
    return true
end

function M.clone(part)
    local pending = storage.pending_wind_parts or {}
    storage.pending_wind_parts = pending
    pending[#pending + 1] = part
end

function M.finish_clones()
    local pending = storage.pending_wind_parts
    if not pending then return end
    storage.pending_wind_parts = nil
    for _, part in ipairs(pending) do
        if part.valid then
            local turbine = at(part.surface, M.owners[part.name], part.position)
            local owner = turbine and storage.turbines[script.register_on_object_destroyed(turbine)]
            if owner then M.ensure(owner) end
            if not owner or (part ~= owner.pole and part ~= owner.base) then part.destroy() end
        end
    end
end

return M
