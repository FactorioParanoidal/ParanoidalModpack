-- The user chose the five Beta 8 KS boilers instead of Bob's fluid boilers.
-- Delete only this family and its conversion recipes, after all Bob/Angels overrides.
-- Existing saves are intentionally unsupported; no migration or replacement on surfaces.
local items, recipes, technologies = {}, {}, {}
for tier = 1, 4 do
    local name = "bob-oil-boiler" .. (tier == 1 and "" or "-" .. tier)
    items[name], recipes[name] = true, true
    -- Quality creates these in data-updates, before this family is retired.
    -- Remove only the retired items' recycling recipes; keep the consumer guard.
    recipes[name .. "-recycling"] = true
    technologies["bob-oil-boiler-" .. tier] = true
    recipes["bob-boiler-" .. (tier + 1) .. "-from-oil-boiler" .. (tier == 1 and "" or "-" .. tier)] = true
    if tier > 1 then
        recipes[name .. "-from-boiler-" .. (tier + 1)] = true
    end
end

-- Do not silently erase unrelated content if a future upstream update adds a consumer.
for name, recipe in pairs(data.raw.recipe) do
    if not recipes[name] then
        for _, list in ipairs({recipe.ingredients or {}, recipe.results or {}}) do
            for _, ingredient in pairs(list) do
                if (ingredient.type or "item") == "item" then
                    assert(not items[ingredient.name or ingredient[1]], "Удалённый жидкостный котёл всё ещё используется в рецепте: " .. name)
                end
            end
        end
    end
end
for name, technology in pairs(data.raw.technology) do
    if not technologies[name] then
        for _, prerequisite in pairs(technology.prerequisites or {}) do
            assert(not technologies[prerequisite], "Технология удалённого жидкостного котла всё ещё требуется для: " .. name)
        end
    end
end
-- All consumers were considered before changing any effect list. An inherited
-- list must not be changed through the technology that happens to be first.
require("tweaks.technology.unlock-batch").remove_where(function(name) return recipes[name] end)
for name in pairs(recipes) do data.raw.recipe[name] = nil end
for name in pairs(technologies) do data.raw.technology[name] = nil end
local retired = require("removals.retired-skins")
for name in pairs(items) do
    data.raw.item[name] = nil
    retired.remove("boiler", name)
end
