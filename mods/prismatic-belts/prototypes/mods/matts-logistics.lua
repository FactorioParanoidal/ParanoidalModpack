if not mods["matts-logistics"] then return end
local transform = require("prototypes.api").transform_belt_and_related_connectables
local argb = require("__reskins-sprite-utils__.colors").from_argb
local rows = {
	{ "ultra-fast", "FF74CC66" }, { "extreme-fast", "FFCC7E66" },
	{ "ultra-express", "FF8F66CC" }, { "extreme-express", "FF667ACC" },
	{ "ultimate", "FF737373", "FFB3B3B3" },
}
for i, row in ipairs(rows) do
	transform(row[1] .. "-transport-belt", {
		logistics_technology = { name = "logistics-" .. (i + 3) },
		belt_animation_set = {
			base_tint = argb("FF737373"), tint_base_as_overlay = false,
			mask_tint = argb(row[2]), arrow_tint = row[3] and argb(row[3]),
		},
	})
end
