-- У мини-поставщика и мини-хранилища своя цена: стальной мини-сундук и три схемы.
-- Не выводить её из позднего рецепта большого сундука: batch01-blue-beta8 возвращает
-- advanced-circuit только полноразмерным аналогам. Порядок предметов и рецептов
-- тоже задаётся раздельно: поздний logistics-menu-beta8 отвечает за рецепты.
if mods["osha_mini_containers"] then
	for _, name in ipairs({
		"mini-logistic-chest-passive-provider",
		"mini-logistic-chest-storage",
	}) do
		local recipe = data.raw.recipe[name]
		if recipe then
			recipe.ingredients = {
				{ type = "item", name = "mini-steel-chest", amount = 1 },
				{ type = "item", name = "electronic-circuit", amount = 3 },
			}
		end
	end

	-- Упорядочиваем предметы внутри их собственной подгруппы по большим аналогам.
	local order_sync = {
		["mini-steel-chest"] = "steel-chest",
		["mini-logistic-chest-passive-provider"] = "passive-provider-chest",
		["mini-logistic-chest-storage"] = "storage-chest",
		["mini-logistic-chest-active-provider"] = "active-provider-chest",
		["mini-logistic-chest-buffer"] = "buffer-chest",
		["mini-logistic-chest-requester"] = "requester-chest",
	}
	for mini, big in pairs(order_sync) do
		local mini_item, big_item = data.raw.item[mini], data.raw.item[big]
		if mini_item and big_item and big_item.order then
			mini_item.order = "a[storage]-" .. big_item.order .. "[" .. mini .. "]"
		end
	end
end
