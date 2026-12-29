-- The stopwatch uses configured capacity as its full-load reference. The
-- estimate can additionally follow the live circuit-controlled hand size.
local function get_stack_size(inserter, prototype)
    local limit = inserter.inserter_stack_size_override
    if limit == 1 then return 1 end
    local capacity = 1 + (prototype.inserter_stack_size_bonus or 0)
    if prototype.uses_inserter_stack_size_bonus ~= false then
        local force = inserter.force
        capacity = capacity + (prototype.bulk and force.bulk_inserter_capacity_bonus or force.inserter_stack_size_bonus)
    end
    return limit > 0 and math.min(limit, capacity) or capacity
end

local function estimated_hand(inserter, prototype, kind)
    if (kind or inserter.type) == 'inserter' then
        local target = inserter.inserter_target_pickup_count
        if target > 0 then return target end
    end
    return get_stack_size(inserter, prototype)
end

local belt_types = {'linked-belt', 'loader-1x1', 'loader', 'splitter', 'transport-belt', 'underground-belt'}
local beltlike = {}
for _, kind in ipairs(belt_types) do beltlike[kind] = true end
belt_types[#belt_types + 1] = 'entity-ghost'

local function belt_speed(inserter, target, position)
    if target and target.valid then
        local kind = target.type
        if kind == 'entity-ghost' then
            if beltlike[target.ghost_type] then return target.ghost_prototype.belt_speed end
        elseif beltlike[kind] then
            return target.prototype.belt_speed
        end
        return nil -- don't substitute a belt under a real chest or wagon
    end
    -- Shortly after placement, or for a ghost, no target may be resolved yet.
    -- Prefer a real belt over a ghost and ignore unrelated overlapping helpers.
    local candidates = inserter.surface.find_entities_filtered{position = position, type = belt_types}
    local ghost
    for i = 1, #candidates do
        local entity = candidates[i]
        if entity.type ~= 'entity-ghost' then return entity.prototype.belt_speed end
        if not ghost and beltlike[entity.ghost_type] then ghost = entity end
    end
    return ghost and ghost.ghost_prototype.belt_speed
end

return {get_stack_size = get_stack_size, estimated_hand = estimated_hand, belt_speed = belt_speed, beltlike = beltlike}
