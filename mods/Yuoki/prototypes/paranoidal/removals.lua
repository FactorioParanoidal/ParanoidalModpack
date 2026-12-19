-- Paranoidal fork: delete removed Yuoki/Engines content at the end of data.lua, before data-updates of other mods
-- (barrels, lighted poles, drill variants etc. are then never generated for it).
local names = require("prototypes.paranoidal.removed-names")
local removed = {}
for _, name in pairs(names) do
	removed[name] = true
end

local keep_types = {
	["recipe-category"] = true,
	["item-subgroup"] = true,
	["item-group"] = true,
	["fuel-category"] = true,
	["ammo-category"] = true,
	["damage-type"] = true,
}
local count = 0
for type_name, prototypes in pairs(data.raw) do
	if not keep_types[type_name] then
		for name in pairs(removed) do
			if prototypes[name] then
				prototypes[name] = nil
				count = count + 1
			end
		end
	end
end

-- Resolve slag before checking each product. Visit even the remaining results of
-- an orphan: the result rows may also be used by another recipe.
local angels, orphan_recipes = mods["angelsrefining"], {}
local empty = {}
for name, recipe in pairs(data.raw.recipe) do
	if angels then
		for _, input in pairs(recipe.ingredients or empty) do
			if input.name == "y-slag" then input.name = "angels-slag" end
		end
	end
	local orphan = false
	for _, result in pairs(recipe.results or empty) do
		if angels and result.name == "y-slag" then result.name = "angels-slag" end
		if removed[result.name] then orphan = true end
	end
	if orphan then orphan_recipes[#orphan_recipes + 1] = name end
end
for _, name in pairs(orphan_recipes) do
	data.raw.recipe[name] = nil
end
table.sort(orphan_recipes)
log("Yuoki (Paranoidal): removed " .. count .. " prototypes and " .. #orphan_recipes .. " recipes yielding them: "
	.. table.concat(orphan_recipes, ", "))
