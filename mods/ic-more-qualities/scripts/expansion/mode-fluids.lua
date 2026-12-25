-- Twin prototypes have the same fluid layout. Fast replacement may still
-- discard contents or rebuild segments with new IDs. Reconcile only the
-- same storages and network, once per segment, using absolute amounts.
local M = {}

local function connections(entity, index)
    local ports = {}
    for _, pipe in pairs(entity.get_fluid_box_pipe_connections(index) or {}) do
        if pipe.target and pipe.target ~= entity then
            ports[#ports + 1] = {target = pipe.target, box = pipe.target_fluidbox_index,
                port = pipe.target_pipe_connection_index}
        end
    end
    return ports
end

local function same_ports(before, after)
    if #before ~= #after then return false end
    for _, a in ipairs(before) do
        local found
        for i, b in ipairs(after) do
            if a.target == b.target and a.box == b.box and a.port == b.port then found = i; break end
        end
        if not found then return false end
        table.remove(after, found)
    end
    return true
end

local function contents(entity, i, segment)
    if segment then return entity.get_fluid_segment_fluid(i) end
    return entity.get_fluid(i)
end

local function capacity(entity, i, segment)
    if segment then return entity.get_fluid_segment_capacity(i) end
    return entity.get_fluid_capacity(i)
end

function M.capture(entity)
    local count = entity.fluids_count
    if count == 0 then return end
    local slots, groups, occupied = {}, {}, false
    for i = 1, count do
        local segment = entity.has_fluid_segment(i)
        local id = segment and entity.get_fluid_segment_id(i)
        local entry = id and groups[id]
        if not entry then
            local fluid = contents(entity, i, segment)
            if fluid and fluid.amount > 0 then occupied = true end
            entry = {first = i, segment = segment, fluid = fluid, capacity = capacity(entity, i, segment)}
            if id then groups[id] = entry end
        end
        slots[i] = {entry = entry, ports = connections(entity, i)}
    end
    if occupied then return slots end
end

-- Include empty slots in this pass: an empty source can merge with a full one.
-- Never write anything until splits, merges and link changes are known.
local function match(entity, slots)
    if #slots ~= entity.fluids_count then return false end
    local destinations, sources = {}, {}
    for i, slot in ipairs(slots) do
        local entry = slot.entry
        if entry.segment ~= entity.has_fluid_segment(i)
            or entry.capacity ~= capacity(entity, i, entry.segment)
            or not same_ports(slot.ports, connections(entity, i)) then return false end
        if entry.segment then
            local id = entity.get_fluid_segment_id(i)
            if (destinations[id] and destinations[id] ~= entry) or (sources[entry] and sources[entry] ~= id) then
                return false
            end
            destinations[id], sources[entry] = entry, id
        end
    end
    return true
end

function M.restore(entity, slots)
    if not slots then return true end
    if not match(entity, slots) then
        log("IC modes: fluid topology changed on " .. entity.name .. "; retaining engine contents")
        return false
    end
    -- Equal capacity and links do not prove the recipe kept its storage
    -- assignments. A former empty box may now contain the missing volume
    -- from a sibling. Never top up the sibling before inspecting that box.
    local pending = {}
    for i, slot in ipairs(slots) do
        local entry, fluid = slot.entry, slot.entry.fluid
        if entry.first == i then
            local current = contents(entity, i, entry.segment)
            local wanted = fluid and fluid.amount or 0
            if current and current.amount > 0 and (wanted <= 0 or current.name ~= fluid.name
                or current.amount > wanted + 1e-6) then
                log("IC modes: incompatible fluid on " .. entity.name .. " storage " .. i)
                return false
            end
            if wanted > 0 and (not current or current.amount < wanted or current.temperature ~= fluid.temperature) then
                local filter
                if entry.segment then filter = entity.get_fluid_segment_filter(i) else filter = entity.get_fluid_filter(i) end
                if (filter and filter.name ~= fluid.name) or wanted > entry.capacity + 1e-6 then
                    log("IC modes: incompatible fluid on " .. entity.name .. " storage " .. i)
                    return false
                end
                pending[#pending + 1] = entry
            end
        end
    end
    local complete = true
    for _, entry in ipairs(pending) do
        local i, fluid = entry.first, entry.fluid
        local restored
        if entry.segment then restored = entity.set_fluid_segment_fluid(i, fluid)
        else restored = entity.set_fluid(i, fluid) end
        if math.abs(restored - fluid.amount) > 1e-6 then
            log("IC modes: truncated " .. entity.name .. " storage " .. i .. ": "
                .. restored .. "/" .. fluid.amount .. " " .. fluid.name)
            complete = false
        end
    end
    return complete
end

return M
