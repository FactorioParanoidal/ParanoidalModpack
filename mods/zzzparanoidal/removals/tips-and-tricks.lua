-- Убирает из «Советов и подсказок» все категории, кроме перечисленных в KEEP_CATEGORIES:
-- своих и сверенных с кодом модов, чьи анимации прогнаны в сборке.
-- Причина: симуляции базовых и модовых подсказок падают в нашей сборке
-- (например, «Создание пачками»: move_cursor без position), а их тексты описывают обычную игру;
-- ванильные разделы заменяются своими (решение пользователя 2026-11-16).
-- Чтобы вернуть категорию, проверьте её анимации и тексты и добавьте в KEEP_CATEGORIES.

local KEEP_CATEGORIES = {
    ["start"] = true,
    -- Презентации «Брак и доводка» и «Качество» (prototypes/tips-and-tricks/quality).
    ["zzz-defects"] = true,
    ["zzz-quality"] = true,
    -- Диспетчерская сеть поездов (prototypes/tips-and-tricks/cybersyn); без cybersyn категории нет.
    ["zzz-cybersyn"] = true,
    ["zzz-helmod"] = true,         -- Helmod production planning lessons; only with Helmod.
    -- Советы форка Yuoki (prototypes/paranoidal/tips.lua в моде Yuoki); без мода категории нет.
    ["yuoki"] = true,
    -- Советы paranoidal-robot-attrition (анимации со скриптом мода, 2026-11-17); без мода категории нет.
    ["pra-robot-attrition"] = true,
    -- Железная дорога сборки (prototypes/tips-and-tricks/railway).
    ["zzz-railway"] = true,
    -- Советы своих и доработанных модов, сверенные с их кодом (2026-11-16); без мода категории нет.
    ["factorissimo"] = true,       -- Paranoidal-factorissimo-4: «Фабрики»
    ["ppd"] = true,                -- paranoidal-power-districts: «Регулируемые районы»
    ["pnuc-automation"] = true,    -- Paranoidal-Nuclear: управление реакторами и схемы без симуляций.
    ["tpr-smog"] = true,           -- ToxicPollution2-reforged: «Токсичный смог»
    ["pab-field-guide"] = true,    -- География Наувиса: статический справочник без симуляций.
    ["bpsb-intro"] = true,         -- blueprint-sandboxes: песочница
    ["bpsb-factorissimo"] = true,  -- blueprint-sandboxes: песочница и фабрики
}

-- Keep only the four workshop simulations, not the other upstream tutorials.
local items = data.raw["tips-and-tricks-item"] or {}
local stages = {"angels-crushing", "angels-floatation", "angels-leaching", "angels-purification"}
if items[stages[1]] then
    local category = "zzz-ore-workshop"
    data:extend({{type = "tips-and-tricks-item-category", name = category, order = "c-a[ore-workshop]"}})
    KEEP_CATEGORIES[category] = true
    for index, name in ipairs(stages) do
        local item = items[name]
        if item then
            item.category, item.order = category, tostring(index)
            item.is_title, item.indent = index == 1, index == 1 and 0 or 1
        end
    end
end

for name, item in pairs(items) do
    if not KEEP_CATEGORIES[item.category] then
        items[name] = nil
    end
end

-- Зависимости оставшихся подсказок — только на оставшиеся.
for _, item in pairs(items) do
    if item.dependencies then
        local kept = {}
        for _, dependency in pairs(item.dependencies) do
            if items[dependency] then kept[#kept + 1] = dependency end
        end
        item.dependencies = #kept > 0 and kept or nil
    end
end

local categories = data.raw["tips-and-tricks-item-category"] or {}
for name in pairs(categories) do
    if not KEEP_CATEGORIES[name] then
        categories[name] = nil
    end
end
