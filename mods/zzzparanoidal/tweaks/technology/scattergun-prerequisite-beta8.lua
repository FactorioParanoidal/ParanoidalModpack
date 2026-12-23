-- Тяжёлая дробовая турель требует обычную пулемётную турель в рецепте.
-- Возвращаем предка Beta 8, сохраняя остальные зависимости 2.0.
local technology = data.raw.technology["w93-scattergun-turrets"]
if technology and data.raw.technology["gun-turret"] then
	bobmods.lib.tech.add_prerequisite(technology.name, "gun-turret")
end
