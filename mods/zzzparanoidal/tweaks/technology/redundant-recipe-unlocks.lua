-- Только согласованные повторы: ранний источник уже среди предков позднего.
-- Независимые ветки, отключённые технологии и служебный реестр MU не трогаем.
-- Столбцы: рецепт, лишнее открытие, сохраняемый источник (nil = рецепт со старта).
local removals = {
    { "angels-catalyst-metal-carrier", "angels-basic-chemistry-3", "angels-basic-chemistry-2" },
    { "angels-catalyst-metal-red", "angels-basic-chemistry-3", "angels-basic-chemistry-2" },
    { "angels-catalyst-metal-yellow", "angels-advanced-chemistry-5", "angels-advanced-chemistry-4" },
    { "angels-liquid-phenol", "angels-advanced-chemistry-5", "k-angels-advanced-chemistry-5" },
    { "bob-copper-tungsten-pipe", "bob-tungsten-processing", "angels-copper-tungsten-smelting-1" },
    { "bob-copper-tungsten-pipe-to-ground", "bob-tungsten-processing", "angels-copper-tungsten-smelting-1" },
    { "bob-copper-tungsten-pipe", "tungsten-alloy-processing", "angels-copper-tungsten-smelting-1" },
    { "bob-copper-tungsten-pipe-to-ground", "tungsten-alloy-processing", "angels-copper-tungsten-smelting-1" },
    { "bob-tungsten-carbide-x", "tungsten-alloy-processing", "bob-tungsten-processing" },
    { "hs_holo_sign", "circuit-network", "lamp" },
    { "copper-nickel-firearm-magazine", "angels-lead-smelting-1" },
    { "glass-from-ore4", "angels-ore-crushing" },
}

local function active(technology)
    return technology and not technology.hidden and technology.enabled ~= false
end

-- Only an actual, usable ancestor guarantees the same access. A duplicate
-- in an independent branch (or a research retired by another port) does not.
local function inherits(technology, retained)
    local seen, stack = {[technology.name] = true}, {technology}
    while #stack > 0 do
        local node = stack[#stack]
        stack[#stack] = nil
        for _, name in ipairs(node.prerequisites or {}) do
            if not seen[name] then
                seen[name] = true
                local parent = data.raw.technology[name]
                if active(parent) then
                    if name == retained then return true end
                    stack[#stack + 1] = parent
                end
            end
        end
    end
    return false
end

for _, entry in ipairs(removals) do
    local recipe = data.raw.recipe[entry[1]]
    local technology = data.raw.technology[entry[2]]
    local retained = entry[3]
    if recipe and active(technology) and bobmods.lib.tech.has_recipe_unlock(entry[2], entry[1]) then
        if (not retained and recipe.enabled ~= false) or (retained and inherits(technology, retained)
            and bobmods.lib.tech.has_recipe_unlock(retained, entry[1])) then
            bobmods.lib.tech.remove_recipe_unlock(entry[2], entry[1])
        end
    end
end
