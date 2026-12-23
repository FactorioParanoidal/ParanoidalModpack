-- Beta 8: одна основная натриевая ступень и отдельная поздняя из Extended Angels.
-- Сохраняем ID II для прежних сохранений. Не переносим остальные поля металлургии и энергетики.
local research = require("tweaks.technology.finite-research")
local unlocks = require("tweaks.technology.unlock-batch")
local technologies = data.raw.technology
local base, redundant, late = "angels-sodium-processing-1", "angels-sodium-processing-2", "angels-sodium-processing-3"
local chlorine = "angels-chlorine-processing-3"
local parents = {chlorine, "angels-coal-processing-3", "angels-nitrogen-processing-2"}
for _, name in ipairs({base, redundant, late, chlorine}) do
	if not technologies[name] or technologies[name].max_level == "infinite" then return end
end
-- Sodium II can already be hidden by another port. It is a donor only.
if not unlocks.active(technologies[base]) or not unlocks.active(technologies[late])
	or not unlocks.active(technologies[chlorine]) then return end
if not research.apply(base, parents) then return end
research.apply(late, {base})

-- Солевой электролиз был у хлора III. Бумажный override 2.0 перенёс его в натрий I.
-- Перераспределяем только названные открытия, переносим и атрибуты исходных эффектов.
unlocks.regroup({
	{base, {
		"angels-liquid-aqueous-sodium-hydroxide", "angels-liquid-aqueous-sodium-hydroxide-reverse",
		"angels-solid-sodium", "angels-solid-sodium-hydroxide", "angels-solid-sodium-carbonate",
		"angels-solid-sodium-carbonate-electrolysis", "angels-solid-sodium-cyanide",
		"angels-solid-sodium-sulfate", "angels-solid-sodium-sulfate-separation",
	}},
	{late, {"angels-solid-sodium-fluoride-1", "angels-solid-sodium-fluoride-2", "Calcium-chloride-Calcium-carbonate"}},
	{redundant, {}},
	{chlorine, {"angels-solid-salt-separation"}},
})
unlocks.remove_where(function(name) return name == "angels-solid-sodium-hypochlorite-decomposition" end)

-- РИТЭГ — точное исключение ПР-037; остальные его предки, пять наук и цена 2.0 прежние.
local redirects = {
	["bob-rtg"] = base,
	["angels-aluminium-smelting-3"] = base,
	["angels-chrome-smelting-3"] = base,
	["angels-glass-smelting-3"] = base,
	["angels-gold-smelting-3"] = late,
	["angels-silver-smelting-3"] = late,
	["advanced-osmium-smelting"] = base,
	["phosphorus-processing-2"] = base,
}
for name, target in pairs(redirects) do
	if technologies[name] then bobmods.lib.tech.replace_prerequisite(name, redundant, target) end
end
research.apply("angels-nitrogen-processing-3", {"angels-nitrogen-processing-2", "angels-advanced-chemistry-3", base, "flammables"})
research.apply("angels-bio-paper-3", {"angels-bio-paper-2", chlorine}, research.unit(50, 30, 3))
research.retire({redundant})
-- Платина/аммоний ПР-038 и плазменные цепи ПР-040 целиком остаются 2.0.
