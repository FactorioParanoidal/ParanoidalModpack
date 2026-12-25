-- Beta 8 normal: собственные открытия и связи military после переноса BI-дротиков.
-- Стоимость уже совпадает; сохраняем все нынешние non-unlock эффекты.
local prerequisites = {
	["military-2"] = { "military", "steel-processing", "logistic-science-pack" },
	["military-3"] = { "chemical-science-pack", "military-science-pack", "angels-aluminium-smelting-1", "flammables" },
}
require("tweaks.technology.finite-research").batch(prerequisites)
local military = data.raw.technology["military"]
if military and data.raw.recipe["light-armor"] then
	bobmods.lib.tech.add_recipe_unlock(military.name, "light-armor")
end
