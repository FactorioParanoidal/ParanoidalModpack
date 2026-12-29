-- Inherit science packs from the actual prerequisite prototypes, including modset changes.
local function complete_packs(name)
	local technology = data.raw.technology[name]
	if not (technology and technology.unit and technology.unit.ingredients) then return end
	local ingredients = technology.unit.ingredients
	local present = {}
	for _, ingredient in pairs(ingredients) do
		present[ingredient[1] or ingredient.name] = true
	end
	for _, prerequisite in pairs(technology.prerequisites or {}) do
		local parent = data.raw.technology[prerequisite]
		local unit = parent and parent.unit
		for _, ingredient in pairs(unit and unit.ingredients or {}) do
			local pack = ingredient[1] or ingredient.name
			if pack and not present[pack] then
				present[pack] = true
				ingredients[#ingredients + 1] = {pack, 1}
			end
		end
	end
end
complete_packs("logistic-memory-unit")
complete_packs("pds-quality-optimization")
complete_packs("pds-memory-archive")
complete_packs("pds-memory-archive-auto")
complete_packs("pds-memory-archive-speed-1")
