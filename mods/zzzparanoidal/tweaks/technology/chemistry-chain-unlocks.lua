-- После OV и позднего восстановления дерева: только открытия, без изменения рецептур.
local moves = {
    -- bi-mineralized-sulfuric-waste остаётся на водоочистке, как в Beta 8 (пачка 01, решение пользователя).
    -- Флотация даёт руду до ранней латуни; перенос в плавку цинка I задерживал бы синюю науку.
    { "bob-zinc-electrolysis-x", "angels-basic-chemistry-2", "angels-ore-floatation" },
    -- Не задерживаем весь ранний фосфор и азот из-за отдельных альтернатив.
    { "angels-solid-tetrasodium-pyrophosphate", "phosphorus-processing-1", "phosphorus-processing-2" },
    { "clowns-diammonium-phosphate-fertilizer", "phosphorus-processing-1", "angels-bio-farm-2" },
    -- Химия II ещё не обеспечивает синий катализатор и полную цепочку винилацетилена.
    { "vinyl-acetlyene-chlorination", "angels-chlorine-processing-2", "angels-advanced-chemistry-3" },
    { "vinyl-chloride-synthesis", "angels-chlorine-processing-2", "angels-advanced-chemistry-3" },
}
require("tweaks.technology.unlock-batch").transfer(moves)

-- Химзавод III — единственная машина этого рецепта; древесный уголь обеспечен его предком.
local chemistry = data.raw.technology["angels-advanced-chemistry-5"]
local charcoal = "bi-tech-coal-processing-1"
if data.raw.recipe["bi-mineralized-sulfuric-waste"] and chemistry and data.raw.technology[charcoal] then
    bobmods.lib.tech.add_prerequisite(chemistry.name, charcoal)
end
