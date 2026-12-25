-- Только проверенные пары normal. Не сокращаем другие ветки по аналогии.
if mods["angelsindustries"] and angelsmods.industries.tech then return end
local technologies = data.raw.technology

local function active(name)
    local t = technologies[name]
    return t and not t.hidden and t.enabled ~= false and not t.research_trigger and t
end

-- Убираем повтор только при наличии указанного прямого предка и действующего
-- пути через него. Не используем саму изменяемую технологию как часть обхода.
local function trim(name, via, candidates)
    local t = active(name)
    if not (t and t.prerequisites and active(via)) then return end
    local direct = {}
    for _, parent in ipairs(t.prerequisites) do direct[parent] = true end
    if not direct[via] then return end
    local needed, remaining = {}, 0
    for _, candidate in ipairs(candidates) do
        if candidate ~= via and direct[candidate] and not needed[candidate] then
            needed[candidate], remaining = true, remaining + 1
        end
    end
    local seen, stack = {[name] = true, [via] = true}, {technologies[via]}
    while remaining > 0 and #stack > 0 do
        local parent = stack[#stack]
        stack[#stack] = nil
        for _, ancestor in ipairs(parent.prerequisites or {}) do
            if not seen[ancestor] then
                seen[ancestor] = true
                local current = active(ancestor)
                if current then
                    if needed[ancestor] then
                        bobmods.lib.tech.remove_prerequisite(name, ancestor)
                        remaining = remaining - 1
                    end
                    stack[#stack + 1] = current
                end
            end
        end
    end
end

-- Пакеты: сохраняем в том числе контроль дефектов и прямые связи с двигателями
-- синей и фиолетовой науки. Компоненты спутника уже требует сама шахта.
trim("logistic-science-pack", "logistics", { "electronics" })
trim("chemical-science-pack", "advanced-circuit", { "angels-sulfur-processing-1", "angels-bronze-smelting-1" })
trim("utility-science-pack", "low-density-structure", { "electric-engine" })
trim("utility-science-pack", "nuclear-power", { "bob-ceramics", "automation-3" })
if not mods["space-age"] and not mods["space-exploration"] then
    trim("space-science-pack", "rocket-silo", { "bob-rtg", "bob-battery-3", "bob-radar-5" })
end

-- Следы разворачивания старой цепочки bob-modules-2..5. Сохраняем источники
-- плат и электроники своего тира, связи камней и пакетов из цены исследований.
trim("quality-module-3", "modules-2", {
    "processing-unit", "angels-bio-processing-crystal-splinter-1",
    "angels-bio-processing-crystal-shard-1", "angels-bio-processing-crystal-shard-2",
})
trim("quality-module-3", "quality-module-2", { "angels-lead-smelting-1" })
trim("bob-quality-module-4", "quality-module-3", {
    "modules", "angels-bio-processing-crystal-shard-1", "angels-lead-smelting-1",
    "bob-advanced-processing-unit", "angels-gold-smelting-1",
})
trim("bob-quality-module-4", "modules-3", { "angels-bio-processing-crystal-full" })
trim("bob-quality-module-5", "bob-quality-module-4", {
    "modules-2", "modules", "advanced-circuit", "angels-bio-processing-crystal-splinter-1",
    "angels-lead-smelting-1", "angels-gold-smelting-1", "angels-bio-processing-crystal-full",
})

-- Повторы из предыдущей ступени. Саму связь между уровнями оставляем.
trim("angels-alloys-smelting-2", "angels-alloys-smelting-1", { "angels-steel-smelting-1" })
trim("angels-alloys-smelting-3", "angels-alloys-smelting-2", { "angels-silver-smelting-1" })
trim("angels-iron-smelting-3", "angels-iron-smelting-2", { "angels-stone-smelting-1" })
trim("angels-lead-smelting-3", "angels-lead-smelting-2", { "angels-stone-smelting-1" })
trim("angels-zinc-smelting-3", "angels-zinc-smelting-2", { "angels-sulfur-processing-2" })
trim("angels-coal-processing-3", "angels-coal-processing-2", { "angels-nitrogen-processing-1" })
trim("angels-resin-3", "angels-resin-2", { "angels-chlorine-processing-3" })
trim("angels-bio-wood-processing-3", "angels-bio-wood-processing-2", { "steel-processing" })
trim("bi-tech-garden-2", "bi-tech-garden-1", { "angels-stone-smelting-2" })
trim("mercury-processing-2", "mercury-processing-1", { "angels-chlorine-processing-2" })
trim("CW-air-filtering-2", "CW-air-filtering-1", { "automation-2" })
