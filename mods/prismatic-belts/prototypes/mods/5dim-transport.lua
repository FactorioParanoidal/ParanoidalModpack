if not mods["5dim_transport"] then return end
local transform = require("prototypes.api").transform_belt_and_related_connectables
local argb = require("__reskins-sprite-utils__.colors").from_argb
local palette = { "FFFFA8F9", "FF58FF4F", "FFB18E77", "FFA168C7", "FFCDCDCB", "FFFF9736", "FF9A9BFF" }
for i, tint in ipairs(palette) do
	local tier = i + 3
	transform(string.format("5d-transport-belt-%02d", tier), {
		logistics_technology = { name = "logistics-" .. tier },
		belt_animation_set = { mask_tint = argb(tint) },
	})
end
