-- После восстановления дерева: поздние альтернативы не задерживают базовое производство.
-- Рецепты, категории, стоимости и вероятности не меняются.
-- Ториевый вариант РИТЭГа исключён из исследования по решению пользователя.
local space_materials = data.raw.technology["extremely-advanced-material-processing"]
if space_materials then
    bobmods.lib.tech.remove_recipe_unlock(space_materials.name, "radioisotope-thermoelectric-generator-thorium")
end
local moves = {
    { "angels-bio-puffer-2", "angels-bio-refugium-hatchery", "angels-bio-refugium-puffer-2" },
    { "angels-bio-puffer-3", "angels-bio-refugium-hatchery", "angels-bio-refugium-puffer-3" },
    { "angels-bio-puffer-4", "angels-bio-refugium-hatchery", "angels-bio-refugium-puffer-3" },
    { "angels-bio-puffer-5", "angels-bio-refugium-hatchery", "angels-bio-refugium-puffer-3" },
    { "angels-wire-coil-insulated-casting-fast", "angels-rubber", "angels-strand-casting-3" },
    { "molten-bronze-alloy-mixing-3", "angels-bronze-smelting-3", "remelting-alloy-mixer-3" },
    { "angels-nuclear-fuel-2", "angels-nuclear-fuel", "thorium-nuclear-fuel-reprocessing-2" },
    -- Действующая ветка; angels-nuclear-fuel выше — отключённый дубликат.
    { "angels-nuclear-fuel-2", "angels-thorium-power", "thorium-nuclear-fuel-reprocessing-2" },
}
require("tweaks.technology.unlock-batch").transfer(moves)
