-- Объединяется только I уровень. II уровень остаётся двумя самостоятельными технологиями.
-- Выполняется после cracking-beta8 и остальных восстановлений дерева.
local target_name, legacy_name = "angels-steam-cracking-1", "angels-oil-steam-cracking-1"
local technologies = data.raw.technology
local target, legacy = technologies[target_name], technologies[legacy_name]
if not (target and legacy) or target.max_level == "infinite" or legacy.max_level == "infinite" then return end
if target.hidden or target.enabled == false then return end
local research = require("tweaks.technology.finite-research")
local unit = research.unit(100, 15, 2)

local parents, seen = {}, {}
for _, technology in ipairs({ target, legacy }) do
    for _, name in ipairs(technology.prerequisites or {}) do
        if name ~= target_name and name ~= legacy_name and not seen[name] then
            parents[#parents + 1], seen[name] = name, true
        end
    end
end
if not research.available(target_name, parents, unit) then return end
-- A third-party bridge between the two branches would become its own
-- ancestor after all consumers are redirected. Keep the two branches then.
local pending = {}
for i, name in ipairs(parents) do pending[i] = name end
while #pending > 0 do
    local parent = technologies[table.remove(pending)]
    for _, name in ipairs(parent and parent.prerequisites or {}) do
        if name == legacy_name or name == target_name then return end
        if not seen[name] then seen[name] = true; pending[#pending + 1] = name end
    end
end
target.prerequisites = parents

local effects, recipes = {}, {}
for _, technology in ipairs({ target, legacy }) do
    for _, effect in ipairs(technology.effects or {}) do
        local description = effect.effect_description
        local evolution = effect.type == "nothing" and type(description) == "table"
            and (description[1] == "research-evolution-factor-effect"
                or description[1] == "research-evolution-factor-effect-range"
                or description[1] == "research-evolution-factor-effect-unknown")
        -- Финальный research-evolution-icon пересчитает одну подсказку по новой цене.
        if not evolution then
            if effect.type ~= "unlock-recipe" or not recipes[effect.recipe] then
                effects[#effects + 1] = table.deepcopy(effect)
                if effect.type == "unlock-recipe" then recipes[effect.recipe] = true end
            end
        end
    end
end
target.effects = effects
target.unit = unit
target.research_trigger = nil

-- Все потребители старой нефтяной технологии наследуют объединённую, без повторов.
-- Do not rebuild unrelated prerequisite lists. Keep the first occurrence
-- of the merged gate even if both former branches appeared in the list.
for _, technology in pairs(technologies) do
    local old = technology.prerequisites
    if old and technology ~= legacy then
        local replaced, present = nil, false
        for index, name in ipairs(old) do
            if name == legacy_name or (present and name == target_name) then
                if not replaced then
                    replaced = {}
                    for i = 1, index - 1 do replaced[i] = old[i] end
                end
                if not present then replaced[#replaced + 1] = target_name end
                present = true
            else
                if name == target_name then present = true end
                if replaced then replaced[#replaced + 1] = name end
            end
        end
        if replaced then technology.prerequisites = replaced end
    end
end

-- Сохраняем ID до Lua-миграции, чтобы прочитать прежнее researched в существующих сейвах.
legacy.hidden = true
legacy.enabled = false
legacy.visible_when_disabled = false
legacy.prerequisites = {}
legacy.effects = {}
