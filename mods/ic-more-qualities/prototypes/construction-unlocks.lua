-- Burner mechanics must see the real recipes before the pack rebuilds recycling.
-- Without AAI the first control technology only exists in data-final-fixes.
local names = require("scripts.expansion.names")
local model = require("scripts.defects.model")
local buildings = {names.workshop, names.post}

local function offer(technology)
    local effects, present = {}, {}
    for _, effect in ipairs(technology.effects or {}) do
        if effect.type == "unlock-recipe" and effect.recipe then present[effect.recipe] = true end
    end
    for _, name in ipairs(buildings) do
        if not present[name] then effects[#effects + 1] = {type = "unlock-recipe", recipe = name} end
    end
    if #effects == 0 then return end
    for _, effect in ipairs(technology.effects or {}) do effects[#effects + 1] = effect end
    technology.effects = effects
end

return function(raw, final)
    local technology = raw.technology["burner-mechanics"]
    if not technology and final then technology = raw.technology[model.research(1).name] end
    if technology then
        offer(technology)
    elseif final then
        for _, name in ipairs(buildings) do raw.recipe[name].enabled = true end
    end

    -- With zzzparanoidal the pack owns reverse recipes, including their time,
    -- eligibility and unlocks. Never replace them after the defect time floor.
    if not final or not mods["recycler"] or mods["zzzparanoidal"] then return end
    local enabled = {}
    for _, name in ipairs(buildings) do
        local key = name .. "-recycling"
        local reverse = raw.recipe[key]
        if reverse then
            reverse.enabled = true
            enabled[key] = true
        end
    end
    local recycling = raw.technology.recycling
    if not (recycling and recycling.effects) then return end
    local kept = {}
    for _, effect in ipairs(recycling.effects) do
        if effect.type ~= "unlock-recipe" or not enabled[effect.recipe] then kept[#kept + 1] = effect end
    end
    if #kept ~= #recycling.effects then recycling.effects = kept end
end
