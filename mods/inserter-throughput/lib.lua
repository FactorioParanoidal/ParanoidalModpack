local function get_stack_size(inserter, prototype)
    local limit = inserter.inserter_stack_size_override
    if limit == 1 then return 1 end
    local force = inserter.force
    local bonus = prototype.bulk and force.bulk_inserter_capacity_bonus or force.inserter_stack_size_bonus
    local capacity = 1 + prototype.inserter_stack_size_bonus + bonus
    -- The configured limit can only reduce the hand's available capacity.
    return limit > 0 and limit < capacity and limit or capacity
end

return {
    get_stack_size = get_stack_size,
}
