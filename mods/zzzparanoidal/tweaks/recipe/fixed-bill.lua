-- Complete Beta 8 price patches, applied at the caller's own stage. Do not
-- cache IDs: OV and the module port replace prototypes between batches.
local M = {}
local api, item = bobmods.lib.recipe, bobmods.lib.item

local function primary(recipe, rows, requested)
	local name = requested or recipe.main_product
	if name and name ~= "" then
		for _, row in ipairs(rows) do if row.name == name then return name end end
		if requested then return false end
		-- A complete replacement can retire the former primary output.
		name = nil
	end
	-- RecipePrototype: an unnamed mixture, an empty bill and an explicit
	-- empty main_product all need the recipe's own icon AND subgroup.
	if (#rows ~= 1 or name == "") and not (recipe.subgroup and (recipe.icon or recipe.icons)) then return false end
	return name
end

-- A missing part must not leave the new time, products or machine category
-- attached to the old bill. Preserve independent product rolls as separate rows.
function M.apply(name, spec)
	local recipe = data.raw.recipe[name]
	if not recipe then return end
	if spec.category and not data.raw["recipe-category"][spec.category] then return end
	local main
	if spec.results then
		for _, row in ipairs(spec.results) do
			if not item.exists(row.type or "item", row.name) then return end
		end
		main = primary(recipe, spec.results, spec.main_product)
		if main == false then return end
	end
	-- Bob stages all inputs in a private list, including duplicate merges.
	-- Only publish the other fields if that entire list was accepted.
	if spec.ingredients and not api.set_ingredients(name, spec.ingredients) then return end
	if spec.category then api.set_main_category(recipe, spec.category) end
	if spec.time or spec.energy_required then recipe.energy_required = spec.time or spec.energy_required end
	if spec.results then
		recipe.results, recipe.main_product = table.deepcopy(spec.results), main
	end
	return recipe
end

function M.batch(definitions, label)
	for name, spec in pairs(definitions) do
		if not M.apply(name, spec) and label then log("zzzparanoidal " .. label .. ": incomplete recipe: " .. name) end
	end
end

function M.inputs(definitions)
	for name, ingredients in pairs(definitions) do M.apply(name, {ingredients = ingredients}) end
end

-- Item-only substitutions, including intermediate positional rows. Rebuild
-- through Bob's merger so two old bricks can become one concrete ingredient.
function M.replace_items(name, replacements, amounts)
	local recipe = data.raw.recipe[name]
	if not (recipe and recipe.ingredients) then return end
	local rows
	for index, part in ipairs(recipe.ingredients) do
		local old = part.name or part[1]
		local target = (part.type or "item") == "item" and replacements[old]
		if target then
			if not item.exists("item", target) then return end
			rows = rows or table.deepcopy(recipe.ingredients)
			local row = rows[index]
			row.name = target
			if amounts and amounts[old] then
				local old_amount, amount = row.amount or row[2], amounts[old]
				if row.ignored_by_stats then
					row.ignored_by_stats = row.ignored_by_stats == old_amount and amount or math.min(row.ignored_by_stats, amount)
				end
				row.amount = amount
			end
		end
	end
	if not rows then return end
	for _, row in ipairs(rows) do
		row.type, row.name, row.amount = row.type or "item", row.name or row[1], row.amount or row[2]
		row[1], row[2] = nil, nil
	end
	return api.set_ingredients(name, rows)
end

return M
