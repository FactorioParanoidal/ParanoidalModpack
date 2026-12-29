local tiers = require("prototypes.bio-tiers")

local function item(spec)
	return {
		type = "item",
		name = spec.name,
		icon = spec.icon,
		icon_size = 64,
		icon_mipmaps = 4,
		subgroup = spec.subgroup,
		order = spec.order,
		place_result = spec.name,
		stack_size = 10,
	}
end

data:extend({
	item(tiers.greenhouse[2]), item(tiers.greenhouse[3]),
	item(tiers.farm[2]), item(tiers.farm[3]),
	item(tiers.reactor[2]), item(tiers.reactor[3]),
})
