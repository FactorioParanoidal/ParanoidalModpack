-- Beta 8: паровой двигатель II требует исследования зелёной науки.
local technology = data.raw.technology["bob-steam-engine-2"]
if technology and data.raw.technology["logistic-science-pack"] then
	bobmods.lib.tech.add_prerequisite(technology.name, "logistic-science-pack")
end
