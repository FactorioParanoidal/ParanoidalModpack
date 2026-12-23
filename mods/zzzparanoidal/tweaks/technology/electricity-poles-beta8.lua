-- Деревянный столб уже доступен со старта (start-menu-beta8).
-- Железная опора остаётся открытием electricity: согласованное отличие от Beta 8.
local technology = data.raw.technology["electricity"]
if technology and technology.effects then
	bobmods.lib.tech.remove_recipe_unlock(technology.name, "small-electric-pole")
end
