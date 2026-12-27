-- The large lab inherits the normal lab's pack order first, then any packs
-- introduced by specialist labs. Never extend a shared inputs array in place.
local labs = data.raw.lab
local large = labs["big-lab"]
if large then
    local inputs, seen = {}, {}
    -- Lab inputs are ItemIDs. Check the two common families first, but
    -- still accept packs belonging to any other registered item subtype.
    local items, tools = data.raw.item, defines.prototypes.item.tool and data.raw.tool
    local function registered(name)
        if items[name] or (tools and tools[name]) then return true end
        for kind in pairs(defines.prototypes.item) do
            local group = data.raw[kind]
            if group and group[name] then return true end
        end
        return false
    end
    local function collect(lab)
        if not (lab and lab.inputs) then return end
        for _, name in ipairs(lab.inputs) do
            -- No registrations occur during this pass. A missing optional
            -- pack need not be searched again for each specialist lab.
            if not seen[name] then
                seen[name] = true
                if registered(name) then inputs[#inputs + 1] = name end
            end
        end
    end
    collect(labs.lab)
    collect(large)
    local names = {}
    for name in pairs(labs) do
        if name ~= "lab" and name ~= "big-lab" then names[#names + 1] = name end
    end
    table.sort(names)
    for _, name in ipairs(names) do collect(labs[name]) end
    if inputs[1] then large.inputs = inputs end
end

-- A later pack policy may restrict some inputs or gate the starting recipe.
local normal, recipe = data.raw.recipe.lab, data.raw.recipe["big-lab"]
if not (normal and recipe) then return end
recipe.enabled = normal.enabled ~= false
local function unlock_position(effects)
    local after
    for i, effect in ipairs(effects) do
        if effect.type == "unlock-recipe" then
            if effect.recipe == "big-lab" then return end
            if effect.recipe == "lab" and not after then after = i + 1 end
        end
    end
    return after
end
for _, technology in pairs(data.raw.technology) do
    local effects = technology.effects
    local after = effects and unlock_position(effects)
    if after then
        local copy = {}
        for i, effect in ipairs(effects) do copy[i] = effect end
        -- Mirror hidden grants, but not a donor-specific effect description.
        table.insert(copy, after, {type = "unlock-recipe", recipe = "big-lab", hidden = effects[after - 1].hidden})
        technology.effects = copy
    end
end
