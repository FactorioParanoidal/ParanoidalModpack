-- After OV.execute. Do not retain ownership across phases: whole technologies
-- and their effects may be replaced between two calls.
local M = {}

-- A disabled branch can still donate effects, but cannot take the last
-- working unlock from another technology. Re-evaluate after each OV pass.
function M.active(technology)
    return technology and technology.enabled ~= false and not technology.hidden and technology.max_level ~= "infinite"
end

local function unlock(recipe, template)
    if template then return table.deepcopy(template) end
    return {type = "unlock-recipe", recipe = recipe}
end

-- Only the named source loses the unlock. A missing source effect is not a
-- veto: several ports also restore unlocks lost during the preceding override.
-- Index each participating owner once. Keep the order of moves (A→B→C) and
-- prefer an existing target effect over the incoming one.
function M.transfer(moves)
    local owners, technologies = {}, data.raw.technology
    local function owner(name)
        local state = owners[name]
        if state then return state end
        state = {rows = {}, first = {}, generated = {}}
        for i, effect in ipairs(technologies[name].effects or {}) do
            state.rows[i] = effect
            if effect.type == "unlock-recipe" and effect.recipe then
                local recipe = effect.recipe
                state.first[recipe] = state.first[recipe] or i
            end
        end
        owners[name] = state
        return state
    end
    for _, move in ipairs(moves) do
        local recipe, from, to = move[1], move[2], move[3]
        local destination = technologies[to]
        local prototype = data.raw.recipe[recipe]
        if prototype and not prototype.hidden and technologies[from] and from ~= to and M.active(destination) then
            local source, target = owner(from), owner(to)
            local index = source.first[recipe]
            -- A disabled or empty first donor can create a placeholder. If
            -- another move supplies the actual effect later, keep its display
            -- fields in that position. Never overwrite an authored destination.
            local template = index and not source.generated[recipe] and source.rows[index]
            local position = target.first[recipe]
            if not position or (template and target.generated[recipe]) then
                position = position or (#target.rows + 1)
                target.rows[position] = unlock(recipe, template)
                target.first[recipe], target.changed = position, true
                target.generated[recipe] = not template or nil
            end
            if index then
                source.first[recipe], source.generated[recipe], source.changed = nil, nil, true
                source.removed = source.removed or {}
                source.removed[recipe] = true
            end
        end
    end
    for name, state in pairs(owners) do
        if state.changed then
            local kept = {}
            for i, effect in ipairs(state.rows) do
                -- If a recipe came back later, only the new position survives.
                if effect.type ~= "unlock-recipe" or not state.removed or not state.removed[effect.recipe]
                    or state.first[effect.recipe] == i then
                    kept[#kept + 1] = effect
                end
            end
            technologies[name].effects = kept
        end
    end
end

function M.move(recipe, from, to)
    M.transfer({{recipe, from, to}})
end

-- Repartition a closed set of owners. Only explicitly reassigned recipes
-- move: third-party additions on the same research retain their original order.
-- A receiver can precede its donor, so collect before publishing any lists.
function M.regroup(groups)
    local owners, destinations, donors, by_name = {}, {}, {}, {}
    for _, group in ipairs(groups) do
        local technology = data.raw.technology[group[1]]
        if technology and technology.max_level ~= "infinite" then
            local owner = by_name[group[1]]
            if not owner then
                owner = {technology = technology, recipes = {}, own = {}, kept = {}}
                owners[#owners + 1], by_name[group[1]] = owner, owner
            end
            if M.active(technology) then
                for _, recipe in ipairs(group[2]) do
                    local prototype = data.raw.recipe[recipe]
                    if prototype and not prototype.hidden and not destinations[recipe] then
                        destinations[recipe] = owner
                        owner.recipes[#owner.recipes + 1] = recipe
                    end
                end
            end
        end
    end
    for _, owner in ipairs(owners) do
        for _, effect in ipairs(owner.technology.effects or {}) do
            local recipe = effect.type == "unlock-recipe" and effect.recipe
            if destinations[recipe] then
                if not donors[recipe] or (donors[recipe].hidden and not effect.hidden) then donors[recipe] = effect end
                if destinations[recipe] == owner and not owner.own[recipe] then owner.own[recipe] = effect end
            else
                owner.kept[#owner.kept + 1] = effect
            end
        end
    end
    for _, owner in ipairs(owners) do
        local effects = {}
        for _, recipe in ipairs(owner.recipes) do
            effects[#effects + 1] = unlock(recipe, owner.own[recipe] or donors[recipe])
        end
        for _, effect in ipairs(owner.kept) do effects[#effects + 1] = effect end
        owner.technology.effects = effects
    end
end

-- Copy the container only at the first removal. Siblings may share the old list.
local function filter(effects, drop, owner)
    local kept, removed = nil, 0
    for i, effect in ipairs(effects) do
        if effect.type == "unlock-recipe" and effect.recipe and drop(effect.recipe, effect, owner) then
            if not kept then
                kept = {}
                for j = 1, i - 1 do kept[j] = effects[j] end
            end
            removed = removed + 1
        elseif kept then kept[#kept + 1] = effect end
    end
    return kept, removed
end

-- Also handles dangling unlocks whose recipe has already been retired.
function M.remove_where(drop)
    local count = 0
    for name, technology in pairs(data.raw.technology) do
        if technology.effects then
            local kept, removed = filter(technology.effects, drop, name)
            if kept then technology.effects = kept; count = count + removed end
        end
    end
    return count
end

-- Global transfers: {recipe, {targets}}. An empty target list removes only.
-- The last valid move wins. Collect metadata before installing any additions:
-- the receiver can precede its donor, or already have a custom unlock of its own.
function M.apply(moves, skip_infinite, prepend)
    local technologies, last = data.raw.technology, {}
    for index, move in ipairs(moves) do
        local recipe, targets = move[1], move[2]
        -- Finite research ports must have *all* live destinations (e.g. the
        -- two cracking branches). Explicit removals and the late Quality
        -- handoff use different contracts; do not require a visible donor.
        local prototype = data.raw.recipe[recipe]
        local available = prototype and (not skip_infinite or not targets[1] or not prototype.hidden)
        for _, name in ipairs(targets) do
            local target = technologies[name]
            if not target or (skip_infinite and not M.active(target)) then available = false; break end
        end
        if available then last[recipe] = index end
    end
    if not next(last) then return end

    local additions, donors = {}, {}
    for index, move in ipairs(moves) do
        local recipe = move[1]
        if last[recipe] == index then
            for _, name in ipairs(move[2]) do
                local target = additions[name] or {order = {}, wanted = {}}
                if not target.wanted[recipe] then
                    target.order[#target.order + 1] = recipe
                    target.wanted[recipe] = true
                    additions[name] = target
                end
            end
        end
    end
    local function moved(recipe, effect, name)
        if not last[recipe] then return false end
        local target = additions[name]
        if target and target.wanted[recipe] == true then target.wanted[recipe] = effect end
        local donor = donors[recipe]
        if not donor or (donor.hidden and not effect.hidden) then donors[recipe] = effect end
        return true
    end
    for name, technology in pairs(technologies) do
        if technology.effects and not (skip_infinite and technology.max_level == "infinite") then
            local kept = filter(technology.effects, moved, name)
            if kept then technology.effects = kept end
        end
    end
    for name, target in pairs(additions) do
        local technology = technologies[name]
        local effects, result = technology.effects or {}, {}
        local function append()
            for _, recipe in ipairs(target.order) do
                local own = target.wanted[recipe]
                if own then
                    result[#result + 1] = unlock(recipe, own ~= true and own or donors[recipe])
                end
            end
        end
        if prepend then append() end
        for _, effect in ipairs(effects) do result[#result + 1] = effect end
        if not prepend then append() end
        technology.effects = result
    end
end

-- Grouped Beta 8 splits list recipes by new owner. Do not remove the
-- existing grants if that owner's price or prerequisite patch was skipped.
function M.split(groups, installed)
    local transfers = {}
    for _, group in ipairs(groups) do
        if installed[group[1]] then
            for _, recipe in ipairs(group[2]) do transfers[#transfers + 1] = {recipe, {group[1]}} end
        end
    end
    M.apply(transfers, true)
end
return M
