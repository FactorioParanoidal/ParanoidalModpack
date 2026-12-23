-- Beta 8: обработка бочек требует исследования зелёной науки.
-- Согласованные открытия рецептов 2.0 не меняются.
local technology = data.raw.technology["bob-fluid-barrel-processing"]
if technology and data.raw.technology["logistic-science-pack"] then
	bobmods.lib.tech.add_prerequisite(technology.name, "logistic-science-pack")
end
