-- Beta 8: бойлер II требует исследования зелёной науки, не только её пакетов.
local technology = data.raw.technology["bob-boiler-2"]
if technology and data.raw.technology["logistic-science-pack"] then
	bobmods.lib.tech.add_prerequisite(technology.name, "logistic-science-pack")
end
