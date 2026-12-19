local chain = require("lib.chain")
local technologies = data.raw.technology

-- 1. Beta 8 cost of foreign infinite technologies. A missing or finite technology is skipped with a log line:
-- the formula is meaningful only for an infinite tier.
for _, entry in ipairs(require("prototypes.infinite-costs")) do
    local technology = technologies[entry.technology]
    if not technology then
        log("paranoidal-upgrade-tech: skipped cost of '" .. entry.technology .. "': technology is missing")
    elseif technology.max_level ~= "infinite" or not technology.unit then
        log("paranoidal-upgrade-tech: skipped cost of '" .. entry.technology .. "': not an infinite unit-based technology")
    else
        technology.unit.count = nil
        technology.unit.count_formula = entry.count_formula
        technology.unit.time = entry.time or technology.unit.time
    end
end

-- 2. Check references at this mod's final-fixes boundary. Subsequent mods may
-- legitimately move prerequisites or replace pack sets; do not restore old ones.
-- Factorio 2.1: a science pack can be of any item type (vanilla packs are plain items).
-- This validation pass never changes items; many tiers use the same packs.
local verified_packs = {}
local function is_science_pack(name)
    if verified_packs[name] then return true end
    for item_type in pairs(defines.prototypes.item) do
        if data.raw[item_type] and data.raw[item_type][name] then
            verified_packs[name] = true
            return true
        end
    end
    return false
end
for _, name in ipairs(chain.names(require("prototypes.chains"))) do
    local technology = technologies[name]
    if not technology then error("paranoidal-upgrade-tech: технология '" .. name .. "' удалена другим модом") end
    for _, prerequisite in ipairs(technology.prerequisites or {}) do
        if not technologies[prerequisite] then
            error("paranoidal-upgrade-tech: '" .. name .. "' требует отсутствующую технологию '" .. prerequisite .. "'")
        end
    end
    local ingredients = technology.unit and technology.unit.ingredients
    if not (ingredients and next(ingredients)) then
        error("paranoidal-upgrade-tech: у технологии '" .. name .. "' отсутствуют научные пакеты")
    end
    for _, ingredient in pairs(ingredients) do
        local pack = ingredient.name or ingredient[1]
        if not is_science_pack(pack) then
            error("paranoidal-upgrade-tech: '" .. name .. "' использует отсутствующий научный пакет '" .. tostring(pack) .. "'")
        end
    end
end
