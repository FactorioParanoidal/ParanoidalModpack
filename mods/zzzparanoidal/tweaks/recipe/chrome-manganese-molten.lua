-- Расплав хрома и марганца (issue #401, решение пользователя 2026-10-20).
-- Angels скрывает их расплав: пластин хрома/марганца в сборке нет. Единственный путь —
-- переплавка из angelsextended-remelting-fixed — брал эти недоступные пластины, поэтому
-- сталь -3/-4 из смесителя была мёртвой (в Beta 8 тоже). Переплавку переводим на черновые
-- слитки в пропорции обычной плавки расплава (12 → 120 за 4 с) и открываем вместе со слитками.
-- Хром — в индукционной печи MK3, как кобальт/золото/титан на той же синей науке.
-- Цикла нет: обратного литья из этих расплавов нет (пластины/рулоны остаются отключены).
-- После OV.execute и меню литья (иконка рецепта и подгруппа задаются там).

local metals = {
	{ name = "manganese", category = "angels-induction-smelting", unlock = "angels-manganese-smelting-1", old = "angels-manganese-smelting-2" },
	{ name = "chrome", category = "angels-induction-smelting-3", unlock = "angels-chrome-smelting-1", old = "angels-chrome-smelting-2" },
}

-- OV leaves disabled items and recipes in data.raw. The first smelt must still
-- yield the ingot and be available by default or on this very research.
local function supplies_ingot(technology, name)
	local item, source = data.raw.item[name], data.raw.recipe[name]
	if not item or item.hidden or not source or source.hidden then return false end
	local available = source.enabled ~= false
	for _, effect in ipairs(technology.effects or {}) do
		if effect.type == "unlock-recipe" and effect.recipe == name then available = true; break end
	end
	if not available then return false end
	for _, row in ipairs(source.results or {}) do
		if (row.type or "item") == "item" and (row.name or row[1]) == name
			and (row.probability or 1) > 0 and (row.amount or row.amount_max or row[2] or 0) > 0 then return true end
	end
	return false
end

-- Read the owner's original effects even if two technologies share one list.
local function detach_unlock(technology, recipe)
	local effects = technology and technology.effects
	if not effects then return end
	local kept, donor = {}, nil
	for _, effect in ipairs(effects) do
		if effect.type == "unlock-recipe" and effect.recipe == recipe then
			if not donor or (donor.hidden and not effect.hidden) then donor = effect end
		else
			kept[#kept + 1] = effect
		end
	end
	if donor then technology.effects = kept end
	return donor
end

for _, metal in ipairs(metals) do
	local recipe_name = "molten-" .. metal.name .. "-remelting"
	local fluid_name = "angels-liquid-molten-" .. metal.name
	local recipe = data.raw.recipe[recipe_name]
	local fluid = data.raw.fluid[fluid_name]
	local technology = data.raw.technology[metal.unlock]
	local ingot = "angels-ingot-" .. metal.name
	if recipe and fluid and technology and not technology.hidden and technology.enabled ~= false
		and technology.max_level ~= "infinite" and data.raw["recipe-category"][metal.category]
		and supplies_ingot(technology, ingot) then
		bobmods.lib.recipe.set_main_category(recipe, metal.category) -- Factorio 2.1: categories[1]
		recipe.energy_required = 4
		recipe.ingredients = { { type = "item", name = ingot, amount = 12 } }
		recipe.results = { { type = "fluid", name = fluid_name, amount = 120 } }
		recipe.main_product = fluid_name
		recipe.enabled = false
		recipe.hidden = nil

		local original = detach_unlock(data.raw.technology[metal.old], recipe_name)
		local separate = detach_unlock(data.raw.technology["remelting-tier-2"], recipe_name)
		local own = detach_unlock(technology, recipe_name)
		local effects = {}
		for i, effect in ipairs(technology.effects or {}) do effects[i] = effect end
		effects[#effects + 1] = table.deepcopy(own or original or separate or { type = "unlock-recipe", recipe = recipe_name })
		technology.effects = effects

		-- Жидкость видна и стоит рядом со своим рецептом в меню литья.
		fluid.hidden = nil
		fluid.hidden_in_factoriopedia = nil
		if recipe.subgroup and data.raw["item-subgroup"][recipe.subgroup] then
			fluid.subgroup = recipe.subgroup
			fluid.order = recipe.order
		end
	else
		log("[chrome-manganese-molten] skipped " .. metal.name)
	end
end
