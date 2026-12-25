paralib = paralib or {}
paralib.utils = paralib.utils or {}
paralib.debugLevels = { NoDebug = 0, DebugToLog = 1, DebugAbort = 2 }
paralib.debug = paralib.debugLevels.DebugToLog

function paralib.ProcessError(message)
	if paralib.debug == paralib.debugLevels.NoDebug then
		return
	end
	if paralib.debug == paralib.debugLevels.DebugToLog then
		log("------------------------")
		log("DEBUG: " .. message)
		log(debug.traceback())
		log("------------------------")
		return
	end
	if paralib.debug == paralib.debugLevels.DebugAbort then
		assert(false, "ОТЛАДКА: " .. message)
	end
end

-- ----------- --
-- BOB LIBRARY --
-- ----------- --

paralib.bobmods = paralib.bobmods or {}
paralib.bobmods.lib = paralib.bobmods.lib or {}
paralib.bobmods.lib.tech = paralib.bobmods.lib.tech or {}
paralib.bobmods.lib.recipe = paralib.bobmods.lib.recipe or {}

---Check that value have proper type
---@param value string
---@param expectedType string
function paralib.EnsureType(value, expectedType)
	if type(value) ~= expectedType then
		paralib.ProcessError(
			serpent.block(value, { maxlevel = 1 })
				.. " expected to have type: "
				.. expectedType
				.. " but it is:"
				.. type(value)
		)
	end
end

---Check that data.raw[section][name] exists
---@param section string
---@param name string
---Factorio 2.1: a science pack can be of any item type (vanilla packs are plain items, mod packs may stay tools)
---@param name string
function paralib.EnsureScienceExists(name)
	for item_type in pairs(defines.prototypes.item) do
		if data.raw[item_type] and data.raw[item_type][name] then return end
	end
	paralib.ProcessError("science pack " .. tostring(name) .. " does not exist!")
end

function paralib.EnsureExists(section, name)
	if not data.raw[section] then
		paralib.ProcessError("data.raw[" .. section .. "] does not exists!")
		return
	end
	if not data.raw[section][name] then
		paralib.ProcessError("data.raw[" .. section .. "][" .. name .. "] does not exists!")
		return
	end
end

---Check that recipe part(ingredient/result) exists
---@param partName string
---@param recipePart table {type = "...", name = "...", amount = ...}
function paralib.utils.EnsureRecipePartExists(partName, recipePart)
	if type(recipePart) ~= "table" then
		paralib.ProcessError("Recipe " .. partName .. " expected to be table. But it is: " .. type(recipePart))
		return
	end
	if not recipePart.type then
		paralib.ProcessError(partName .. ".type not found!")
		return
	end
	if not recipePart.name then
		paralib.ProcessError(partName .. ".name not found!")
		return
	end
	if type(recipePart.amount) == "number" then return true end
	if partName == "result" and recipePart.amount == nil
		and type(recipePart.amount_min) == "number" and type(recipePart.amount_max) == "number" then
		return true
	end
	paralib.ProcessError(partName .. ".amount not found!")
end

function paralib.utils.IsTablesEqual(tbl1, tbl2)
	if type(tbl1) ~= "table" or type(tbl2) ~= "table" then
		return false
	end

	return table.compare(tbl1, tbl2)
end

---Check that given table is array
---@param tbl table
function paralib.utils.IsArray(tbl)
	if type(tbl) ~= "table" then
		return false
	end
	local size, count = #tbl, 0
	for key in pairs(tbl) do
		if type(key) ~= "number" or key < 1 or key > size or key % 1 ~= 0 then return false end
		count = count + 1
	end
	return count == size
end

function paralib.EnsureIngredientExists(ingredient)
	return paralib.utils.EnsureRecipePartExists("ingredient", ingredient)
end

function paralib.EnsureResultExists(result)
	return paralib.utils.EnsureRecipePartExists("result", result)
end

-- ---------------------------- --
-- TECHNOLOGY FUNCTION WRAPPERS --
-- ---------------------------- --
function paralib.bobmods.lib.tech.add_prerequisite(techBase, techRequired)
	paralib.EnsureExists("technology", techBase)
	paralib.EnsureExists("technology", techRequired)
	bobmods.lib.tech.add_prerequisite(techBase, techRequired)
end
function paralib.bobmods.lib.tech.replace_prerequisite(techBase, techOld, techNew)
	paralib.EnsureExists("technology", techBase)
	paralib.EnsureExists("technology", techOld)
	paralib.EnsureExists("technology", techNew)
	bobmods.lib.tech.replace_prerequisite(techBase, techOld, techNew)
end

function paralib.bobmods.lib.tech.remove_prerequisite(techBase, techRequired)
	paralib.EnsureExists("technology", techBase)
	paralib.EnsureExists("technology", techRequired)
	if not data.raw.technology[techBase] then
		return
	end
	local prereqExists = false
	for _, prereq in ipairs(data.raw.technology[techBase].prerequisites or {}) do
		if prereq == techRequired then
			prereqExists = true
			break
		end
	end
	if not prereqExists then
		paralib.ProcessError("Required technology: " .. techRequired .. " not in prerequisites of tech: " .. techBase)
		return
	end
	bobmods.lib.tech.remove_prerequisite(techBase, techRequired)
end

function paralib.bobmods.lib.tech.add_recipe_unlock(tech, recipe)
	paralib.EnsureExists("technology", tech)
	paralib.EnsureExists("recipe", recipe)
	bobmods.lib.tech.add_recipe_unlock(tech, recipe)
end
function paralib.bobmods.lib.tech.remove_recipe_unlock(tech, recipe)
	paralib.EnsureExists("technology", tech)
	paralib.EnsureExists("recipe", recipe)
	bobmods.lib.tech.remove_recipe_unlock(tech, recipe)
end

function paralib.bobmods.lib.tech.hide(tech)
	paralib.EnsureExists("technology", tech)
	bobmods.lib.tech.hide(tech)
end

function paralib.bobmods.lib.tech.remove_science_pack(tech, pack)
	paralib.EnsureExists("technology", tech)
	paralib.EnsureScienceExists(pack)
	bobmods.lib.tech.remove_science_pack(tech, pack)
end

function paralib.bobmods.lib.tech.set_science_packs(tech, packs)
	paralib.EnsureExists("technology", tech)
	bobmods.lib.tech.set_science_packs(tech, packs)
end

function paralib.bobmods.lib.tech.replace_science_pack(tech, packOld, packNew)
	paralib.EnsureExists("technology", tech)
	paralib.EnsureScienceExists(packOld)
	paralib.EnsureScienceExists(packNew)
	bobmods.lib.tech.replace_science_pack(tech, packOld, packNew)
end

-- ------------------------ --
-- RECIPE FUNCTION WRAPPERS --
-- ------------------------ --
function paralib.bobmods.lib.recipe.enabled(recipe, bool)
	paralib.EnsureExists("recipe", recipe)
	bobmods.lib.recipe.enabled(recipe, bool)
end

function paralib.bobmods.lib.recipe.hide(recipe)
	paralib.EnsureExists("recipe", recipe)
	bobmods.lib.recipe.hide(recipe)
end

function paralib.bobmods.lib.recipe.set_result(recipe, result)
	paralib.EnsureExists("recipe", recipe)
	if paralib.EnsureResultExists(result) then bobmods.lib.recipe.set_result(recipe, result) end
end

function paralib.bobmods.lib.recipe.set_results(recipe, results)
	assert(bobmods.lib.recipe.set_results == nil, "Перепишите меня, чтобы использовать bobmods.lib.recipe.set_results, пожалуйста!")
	paralib.EnsureExists("recipe", recipe)
	local prototype = data.raw.recipe[recipe]
	if not prototype then return end
	if not paralib.utils.IsArray(results) then
		paralib.ProcessError("Expected an array of products")
		return
	end
	for _, result in ipairs(results) do
		if not paralib.EnsureResultExists(result) then return end
	end
	prototype.results = table.deepcopy(results)
end

function paralib.bobmods.lib.recipe.add_result(recipe, result)
	paralib.EnsureExists("recipe", recipe)
	if paralib.EnsureResultExists(result) then bobmods.lib.recipe.add_result(recipe, result) end
end

function paralib.bobmods.lib.recipe.remove_result(recipe, result)
	paralib.EnsureExists("recipe", recipe)
	paralib.EnsureType(result, "string")
	if type(result) == "string" then bobmods.lib.recipe.remove_result(recipe, result) end
end

function paralib.bobmods.lib.recipe.clear_ingredients(recipe)
	paralib.EnsureExists("recipe", recipe)
	bobmods.lib.recipe.clear_ingredients(recipe)
end

function paralib.bobmods.lib.recipe.add_ingredient(recipe, ingredient)
	paralib.EnsureExists("recipe", recipe)
	paralib.EnsureIngredientExists(ingredient)
	bobmods.lib.recipe.add_ingredient(recipe, ingredient)
end

function paralib.bobmods.lib.recipe.add_new_ingredient(recipe, ingredient)
	paralib.EnsureExists("recipe", recipe)
	paralib.EnsureIngredientExists(ingredient)
	bobmods.lib.recipe.add_new_ingredient(recipe, ingredient)
end

function paralib.bobmods.lib.recipe.remove_ingredient(recipe, ingredient)
	paralib.EnsureExists("recipe", recipe)
	paralib.EnsureType(ingredient, "string")
	bobmods.lib.recipe.remove_ingredient(recipe, ingredient)
end

function paralib.bobmods.lib.recipe.replace_ingredient(recipe, ingredientOld, ingredientNew)
	paralib.EnsureExists("recipe", recipe)
	--оба аргумента здесь — имена ингредиентов
	paralib.EnsureType(ingredientOld, "string")
	paralib.EnsureType(ingredientNew, "string")
	bobmods.lib.recipe.replace_ingredient(recipe, ingredientOld, ingredientNew)
end

function paralib.bobmods.lib.recipe.set_ingredients(recipe, ingredients)
	paralib.EnsureExists("recipe", recipe)
	if not paralib.utils.IsArray(ingredients) then
		paralib.ProcessError("Ingredient expected to be array but it is not!")
		return
	end
	for _, ingredient in ipairs(ingredients) do
		if not paralib.EnsureIngredientExists(ingredient) then return end
	end
	return bobmods.lib.recipe.set_ingredients(recipe, ingredients)
end

function paralib.bobmods.lib.recipe.set_ingredient(recipe, ingredient)
	paralib.EnsureExists("recipe", recipe)
	paralib.EnsureIngredientExists(ingredient)
	bobmods.lib.recipe.set_ingredient(recipe, ingredient)
end

function paralib.bobmods.lib.recipe.set_energy_required(recipe, time)
	paralib.EnsureExists("recipe", recipe)
	bobmods.lib.recipe.set_energy_required(recipe, time)
end

-- -------------- --
-- ANGELS LIBRARY --
-- -------------- --

paralib.angelsmods = paralib.angelsmods or {}
paralib.angelsmods.functions = paralib.angelsmods.functions or {}

function paralib.angelsmods.functions.allow_productivity(recipe)
	paralib.EnsureExists("recipe", recipe)
	angelsmods.functions.allow_productivity(recipe)
end
