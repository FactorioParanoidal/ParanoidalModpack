-- Ограничиваем виды эффектов, а не канал маяков. Категории устанавливаемых
-- модулей базовых скважин уточняет building-module-compatibility-1_1.
for _, name in ipairs({ "angels-thermal-extractor", "angels-thermal-bore" }) do
	data.raw["mining-drill"][name].allowed_effects = { "consumption", "pollution" }
end

