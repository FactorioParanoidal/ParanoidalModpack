-- Beta 8 normal: отдельные исследования дробления, дротиков и переработки биомассы.
-- После bio-growing и OV.execute. Машины, энергетика и эффекты оружия остаются 2.0.
if not mods["Bio_Industries_2"] then return end
local research = require("tweaks.technology.finite-research")
local clones = {
	["bi-tech-stone-crushing-1"] = { "steel-processing", { "technology-name.paranoidal-crushed-stone-grinding" } },
	["bi-dart-turret"] = { "military", { "entity-name.bi-dart-turret" } },
	["bi-tech-darts-1"] = { "military", { "item-name.bi-dart-magazine-standard" } },
	["bi-tech-darts-2"] = { "military-2", { "item-name.bi-dart-magazine-enhanced" } },
	["bi-tech-darts-3"] = { "military-3", { "item-name.bi-dart-magazine-poison" } },
	["bi-tech-biomass-reprocessing-1"] = { "bi-tech-advanced-biotechnology", { "recipe-name.bi-biomass-2" } },
	["bi-tech-biomass-reprocessing-2"] = { "bi-tech-advanced-biotechnology-2", { "recipe-name.bi-biomass-3" } },
	["bi-tech-biomass-conversion"] = { "bi-tech-advanced-biotechnology", { "recipe-name.bi-biomass-conversion-1" } },
	["bi-tech-cellulose-1"] = { "bi-tech-organic-plastic", { "recipe-name.bi-cellulose-1" } },
	["bi-tech-cellulose-2"] = { "bi-tech-organic-plastic", { "recipe-name.bi-cellulose-2" } },
}
local definitions = {
	["bi-tech-stone-crushing-1"] = { 75, 30, { "automation-science-pack" }, { "steel-processing" } },
	["bi-dart-turret"] = { 1, 30, { "automation-science-pack" }, {} },
	["bi-tech-darts-1"] = { 50, 30, { "automation-science-pack" }, { "military" } },
	["bi-tech-darts-2"] = { 225, 30, { "automation-science-pack", "logistic-science-pack" }, { "bi-tech-darts-1", "plastics" } },
	["bi-tech-darts-3"] = { 120, 30, { "automation-science-pack", "logistic-science-pack", "military-science-pack", "chemical-science-pack" }, { "bi-tech-darts-2", "military-3" } },
	["bi-tech-biomass-reprocessing-1"] = { 250, 30, { "automation-science-pack", "logistic-science-pack", "chemical-science-pack" }, { "bi-tech-biomass" } },
	["bi-tech-biomass-reprocessing-2"] = { 175, 30, { "automation-science-pack", "logistic-science-pack", "chemical-science-pack", "production-science-pack" }, { "bi-tech-biomass-reprocessing-1", "production-science-pack" } },
	["bi-tech-biomass-conversion"] = { 300, 30, { "automation-science-pack", "logistic-science-pack", "chemical-science-pack" }, { "bi-tech-biomass", "lubricant" } },
	["bi-tech-cellulose-1"] = { 250, 30, { "automation-science-pack", "logistic-science-pack", "chemical-science-pack" }, { "bi-tech-biomass" } },
	["bi-tech-cellulose-2"] = { 250, 30, { "automation-science-pack", "logistic-science-pack", "chemical-science-pack", "production-science-pack" }, { "bi-tech-cellulose-1", "battery", "production-science-pack" } },
	["bi-tech-organic-plastic"] = { 175, 30, { "automation-science-pack", "logistic-science-pack", "chemical-science-pack", "production-science-pack" }, { "bi-tech-cellulose-1", "angels-advanced-oil-processing", "production-science-pack" } },
}
local installed = research.split(clones, definitions)
-- Прежний ID остаётся в сохранениях; вместо камнедробилки с петлёй камень → щебень → камень открываем bi-sand.
local grinding = installed["bi-tech-stone-crushing-1"]
if grinding then
	grinding.localised_name = { "technology-name.paranoidal-crushed-stone-grinding" }
	grinding.localised_description = { "technology-description.paranoidal-crushed-stone-grinding" }
end
-- В AAI пользовательской Beta 8 военная ветка начиналась после дротиковой турели.
if installed["bi-dart-turret"] then research.apply("military", {"bi-dart-turret"}) end
local moves = {
	{ "bi-tech-stone-crushing-1", { "bi-sand" } },
	{ "bi-dart-turret", { "bi-dart-turret", "bi-dart-magazine-basic", "bi-dart-rifle" } },
	{ "bi-tech-darts-1", { "bi-dart-magazine-standard" } },
	{ "bi-tech-darts-2", { "bi-dart-magazine-enhanced" } },
	{ "bi-tech-darts-3", { "bi-dart-magazine-poison" } },
	{ "bi-tech-biomass-reprocessing-1", { "bi-biomass-2", "bi-bio-reactor-2" } },
	{ "bi-tech-biomass-reprocessing-2", { "bi-biomass-3", "bi-bio-reactor-3" } },
	{ "bi-tech-biomass-conversion", { "bi-biomass-conversion-1", "bi-biomass-conversion-2", "bi-biomass-conversion-3", "bi-biomass-conversion-4" } },
	{ "bi-tech-cellulose-1", { "bi-cellulose-1", "bi-sulfur-angels" } },
	{ "bi-tech-cellulose-2", { "bi-cellulose-2", "bi-plastic-2", "bi-battery" } },
	{ "bi-tech-organic-plastic", { "bi-plastic-1" } },
}
require("tweaks.technology.unlock-batch").split(moves, installed)
if installed["bi-tech-cellulose-2"] and installed["bi-tech-biomass-reprocessing-2"] then
	research.retire({"bi-tech-advanced-biotechnology-2"})
end
