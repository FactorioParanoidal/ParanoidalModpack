if not (mods["UltimateBelts"] or mods["UltimateBeltsSpaceAge"] or mods["NovasUltimateBelts"] or mods["UltimateBeltsSpaceAgeFork"]) then return end
local transform = require("prototypes.api").transform_belt_and_related_connectables
local argb = require("__reskins-sprite-utils__.colors").from_argb

local function belt(prefix, tint, brighten, targets)
	-- The moving belt uses an opaque arrow, the icons a dim additive one.
	local arrow = brighten and { 0.2, 0.2, 0.2, 0 } or nil
	transform(prefix .. "-belt", {
		logistics_technology = { name = prefix .. "-logistics", arrow_tint = arrow },
		belt_icon = { use_three_arrow_variant = true, arrow_tint = arrow },
		belt_animation_set = {
			base_tint = argb("FF404040"), mask_tint = argb(tint),
			arrow_tint = brighten and argb("FF555555") or nil,
		},
		forced_connectable_belt_entities = targets,
	})
end

belt("ultra-fast", "FF00B30C", false, { { name = "ultra-fast-splitter", type_name = "splitter" } })
belt("extreme-fast", "FFE00000", true)
belt("ultra-express", "E83604B5", true)
belt("extreme-express", "FF002BFF", true)
belt("ultimate", "D100FFDD", false, {
	{ name = "original-ultimate-splitter", type_name = "splitter" },
	{ name = "original-ultimate-underground-belt", type_name = "underground-belt" },
})
belt("original-ultimate", "D100FFDD")
