-- После OV.execute и поздних рецептурных правок: один предмет смолы, без ребаланса.
local old_name, new_name = "bob-resin", "resin"
local resin = data.raw.item[new_name]
if not (resin and data.raw.item[old_name]) then return end

-- Validate the entire recipe rewrite before retiring the item. Mixed bills
-- must combine compatible rows or retain both original items unchanged.
local aliases = require("tweaks.recipe.item-aliases")
local targets = {[old_name] = new_name}
local ok, conflict = aliases.recipes(data.raw.recipe, targets)
if not ok then
	log("zzzparanoidal: retaining distinct resin ingredients for " .. conflict)
	return
end
aliases.triggers(data.raw.technology, targets)
aliases.other_products(data.raw, targets)

-- Не переименовываем recipe ID: сохраняются исследования и задания машин.
for _, name in ipairs({ "angels-solid-resin", "angels-bio-resin-wood-reprocessing" }) do
	local recipe = data.raw.recipe[name]
	if recipe then recipe.localised_name = { "item-name." .. new_name } end
end

-- У скрытых старых рецептов и растворения смолы остались явно заданные иконки кучки.
for _, name in ipairs({ "bob-resin-wood", "bob-resin-oil" }) do
	local recipe = data.raw.recipe[name]
	if recipe then
		recipe.icon = resin.icon
		recipe.icon_size = resin.icon_size
		recipe.icons = table.deepcopy(resin.icons)
	end
end
local liquification = data.raw.recipe["angels-bio-resin-resin-liquification"]
if liquification and resin.icon then
	for _, layer in pairs(liquification.icons or {}) do
		if layer.icon == "__bobplates__/graphics/icons/resin.png"
			or layer.icon == "__bobelectronics__/graphics/icons/resin.png" then
			-- Сохраняем размер и положение маленького ингредиента в составной иконке.
			layer.scale = (layer.scale or 1) * (layer.icon_size or 32) / (resin.icon_size or 64)
			layer.icon, layer.icon_size = resin.icon, resin.icon_size or 64
		end
	end
end

-- Angels собирает эту подсказку до нашей замены; не оставляем битый item-тег.
local function replace_description(value)
	if type(value) == "table" then
		for key, child in pairs(value) do value[key] = replace_description(child) end
	elseif type(value) == "string" then
		if value == "item-name." .. old_name then return "item-name." .. new_name end
		return (value:gsub("%[img=item/bob%-resin%]", "[img=item/resin]")
			:gsub("%[item=bob%-resin%]", "[item=resin]"))
	end
	return value
end
for _, tip in pairs(data.raw["tips-and-tricks-item"] or {}) do
	tip.localised_description = replace_description(tip.localised_description)
end

-- Здесь заменены только ссылки в прототипах. Перенос старых запасов bob-resin
-- требует отдельной миграции сохранения. Самостоятельные angels-bio-resin / angels-liquid-resin не затрагиваются.
data.raw.item[old_name] = nil
