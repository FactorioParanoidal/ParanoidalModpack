-- Immutable names and artwork for the six upgrades. Entities, items and
-- recipes are registered separately, and must not read each other's edits.
local icons = "__zzzparanoidal__/graphics/Bio_Industries_graphics/graphics/icons/entity/"
local function family(base, icon, category, subgroup, order2, order3)
	local function tier(suffix, order)
		return {
			name = base .. suffix,
			icon = icons .. icon .. suffix .. ".png",
			category = category .. suffix,
			subgroup = subgroup,
			order = order,
		}
	end
	return {category = category, [2] = tier("-2", order2), [3] = tier("-3", order3)}
end

local farm_group = "bio-bio-farm-fluid-entity"
return {
	greenhouse = family("bi-bio-greenhouse", "greenhouse", "biofarm-mod-greenhouse", farm_group, "aa[bi]", "aaa[bi]"),
	farm = family("bi-bio-farm", "biofarm", "biofarm-mod-farm", farm_group, "bb[bi]", "bbb[bi]"),
	reactor = family("bi-bio-reactor", "bioreactor", "biofarm-mod-bioreactor", "bio-bio-fuel-fluid", "aa", "aaa"),
}
