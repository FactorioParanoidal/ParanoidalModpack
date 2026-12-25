-- Beta 8 normal: обычный/железобетон в ценах химических построек, не кирпичи Angels.
-- Только перечисленные рецепты; характеристики, категории и продуктивность остаются 2.0.
local buildings = {
	"angels-electrolyser-3", "angels-electrolyser-4", "angels-advanced-chemical-plant-2",
	"angels-gas-refinery-2", "angels-gas-refinery-3",
	"angels-gas-refinery-small-2", "angels-gas-refinery-small-3", "angels-gas-refinery-small-4",
	"angels-separator-2", "angels-separator-3", "angels-separator-4",
	"angels-steam-cracker-3", "angels-steam-cracker-4",
}
local concrete = {
	["angels-concrete-brick"] = "concrete",
	["angels-reinforced-concrete-brick"] = "refined-concrete",
	["angels-titanium-concrete-brick"] = "refined-concrete",
}
local replace = require("tweaks.recipe.fixed-bill").replace_items
for _, name in ipairs(buildings) do replace(name, concrete) end
-- Включённая в 2.0 платина переключила ветку petrochem override.
-- Возвращаем конкретные руды катализаторов, не отключаем платину/её добычу.
replace("angels-catalyst-metal-blue", { ["bob-gold-ore"] = "bob-cobalt-ore" })
replace("angels-catalyst-metal-yellow", { ["angels-platinum-ore"] = "bob-nickel-ore" })
