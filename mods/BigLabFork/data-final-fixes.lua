local inputs = {}
for _, lab in pairs(data.raw.lab) do
    for _, input in pairs(lab.inputs) do
        inputs[input] = true
    end
end

local biglab = data.raw.lab["big-lab"]

local c = 0
for input in pairs(inputs) do
    c = c + 1
    biglab.inputs[c] = input
end

-- Follow the normal lab even in overhauls that make it a starting recipe.
local normal = data.raw.recipe.lab
if normal then data.raw.recipe["big-lab"].enabled = normal.enabled ~= false end
for _, technology in pairs(data.raw.technology) do
    local effects = technology.effects
    if effects then
        local after
        for i, effect in ipairs(effects) do
            if effect.type == "unlock-recipe" then
                if effect.recipe == "big-lab" then after = nil; break end
                if effect.recipe == "lab" then after = after or i + 1 end
            end
        end
        if after then table.insert(effects, after, {type = "unlock-recipe", recipe = "big-lab"}) end
    end
end