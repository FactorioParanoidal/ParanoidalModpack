-- Ограничиваем виды эффектов, а не канал маяков. Категории устанавливаемых
-- модулей базовых скважин уточняет building-module-compatibility-1_1.
for _, name in ipairs({ "angels-thermal-extractor", "angels-thermal-bore" }) do
	local drill = data.raw["mining-drill"][name]
	if drill then drill.allowed_effects = { "consumption", "pollution" } end
end

