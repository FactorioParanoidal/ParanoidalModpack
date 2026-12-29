-- The building accepts all preceding mixer tiers, a recipe belongs to just
-- one. Other mods' categories are independent of this ladder in Factorio 2.1.
local categories = { "molten-alloy-mixing", "molten-alloy-mixing-2", "molten-alloy-mixing-3", "molten-alloy-mixing-4" }
local owned = {}
for _, category in ipairs(categories) do owned[category] = true end
local tiers = require("__angelsextended-remelting-fixed__.prototypes.mixer-tiers")
local M = { categories = categories, tiers = tiers }

local function machine(tier)
	local spec = tiers[tier]
	return spec and data.raw["assembling-machine"][spec.name]
end

local function with_other_categories(list, original)
	for _, category in ipairs(original or {}) do
		if not owned[category] then list[#list + 1] = category end
	end
	return list
end

function M.configure()
	for tier = 1, #categories do
		local mixer = machine(tier)
		if mixer then
			local list = {}
			for level = 1, tier do
				local category = categories[level]
				if data.raw["recipe-category"][category] then list[#list + 1] = category end
			end
			mixer.crafting_categories = with_other_categories(list, mixer.crafting_categories)
		end
	end
end

-- Read live prototypes again after OV; an earlier assignment is not evidence
-- that the destination still supports that process.
function M.supports(tier)
	local mixer, category = machine(tier), categories[tier]
	if not mixer or mixer.hidden or not data.raw["recipe-category"][category] then return false end
	for _, other in ipairs(mixer.crafting_categories or {}) do
		if other == category then return true end
	end
	return false
end

function M.assign(recipe, tier)
	if not recipe.categories or not owned[recipe.categories[1]] or not M.supports(tier) then return false end
	recipe.categories = with_other_categories({categories[tier]}, recipe.categories)
	return true
end

return M
