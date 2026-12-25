-- ПР-033: связи обычных тиров Beta 8, без отдельной фильтрующей линейки.
-- Unit, эффекты вместимости и бесконечные технологии не меняем.
local prerequisites = {
	["bulk-inserter"] = { "fast-inserter" },
	["bob-express-inserter"] = { "fast-inserter", "logistics-3" },
	["bob-turbo-inserter"] = { "logistics-4" },
}
require("tweaks.technology.finite-research").batch(prerequisites)

-- ПР-034: ровно один предок электробура, не цена/рецепт/характеристики добычи.
local mining = data.raw.technology["electric-mining-drill"]
if mining and mining.max_level ~= "infinite" then
	bobmods.lib.tech.remove_prerequisite(mining.name, "automation-science-pack")
end
-- ПР-035: вся follower-robot-count цепь остаётся 2.0, патч ей не требуется.
