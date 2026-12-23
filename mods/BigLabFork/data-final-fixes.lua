-- The large lab inherits the normal lab's pack order first, then any packs
-- introduced by specialist labs. Never extend a shared inputs array in place.
local labs = data.raw.lab
local large = labs["big-lab"]
if large then
    local inputs, known = {}, {}
    -- Lab inputs are ItemIDs. Base 2.1 uses items, while Bob's packs are tools.
    local function registered(name)
        if data.raw.item[name] then return true end
        for kind in pairs(defines.prototypes.item) do
            if data.raw[kind] and data.raw[kind][name] then return true end
        end
        return false
    end
    local function collect(lab)
        for _, name in ipairs(lab and lab.inputs or {}) do
            if not known[name] and registered(name) then
                known[name] = true
                inputs[#inputs + 1] = name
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
for _, technology in pairs(data.raw.technology) do
    local effects = technology.effects
    local after
    for i, effect in ipairs(effects or {}) do
        if effect.type == "unlock-recipe" then
            if effect.recipe == "big-lab" then after = nil; break end
            if effect.recipe == "lab" and not after then after = i + 1 end
        end
    end
    if after then
        local copy = {}
        for i, effect in ipairs(effects) do copy[i] = effect end
        -- Mirror hidden grants, but not a donor-specific effect description.
        table.insert(copy, after, {type = "unlock-recipe", recipe = "big-lab", hidden = effects[after - 1].hidden})
        technology.effects = copy
    end
end
