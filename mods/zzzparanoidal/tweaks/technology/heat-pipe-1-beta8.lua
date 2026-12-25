-- Beta 8: тепловая труба I требует исследования зелёной науки.
local technology = data.raw.technology["bob-heat-pipe-1"]
if technology and data.raw.technology["logistic-science-pack"] then
	bobmods.lib.tech.add_prerequisite(technology.name, "logistic-science-pack")
end
