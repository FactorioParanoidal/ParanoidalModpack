-- Resolve only known base/mask pairs. Do not recolor the shared tier texture.
local bakes = require("prototypes.functions.highlight-bake-v5-data")
local aliases = {
	["__reskins-bobs__/graphics/icons/assembly/bob-electric-mixing-furnace/bob-electric-mixing-furnace-icon-highlights.png"] = "__reskins-bobs__/graphics/icons/assembly/electric-furnace/electric-furnace-icon-highlights.png",
	["__reskins-bobs__/graphics/icons/vehicle-equipment/vehicle-part-chargepad/vehicle-part-chargepad-icon-highlights.png"] = "__reskins-bobs__/graphics/icons/equipment/part-chargepad/part-chargepad-icon-highlights.png",
	["__reskins-bobs__/graphics/technology/plates/advanced-material-processing/advanced-material-processing-technology-highlights.png"] = "__reskins-bobs__/graphics/technology/plates/electric-mixing-furnace/electric-mixing-furnace-technology-highlights.png",
}

local function color_components(color)
	if not color then return 1, 1, 1, 1 end
	local r, g, b = color.r or color[1] or 0, color.g or color[2] or 0, color.b or color[3] or 0
	local a = color.a or color[4]
	-- Factorio interprets the whole color as bytes when any supplied channel exceeds 1.
	local range = math.max(r, g, b, a or 0) > 1 and 255 or 1
	return r / range, g / range, b / range, a and a / range or 1
end

-- Called before extras are appended. Only allocate a light layer if it survives.
return function(base, mask, light)
	local highlight = aliases[light] or light
	local source = bakes[highlight]
	if not source then return light end
	if mask.icon ~= source.mask then source = source.extra and source.extra[mask.icon] end
	local baked = source and source[base.icon]
	if not baked then return light end

	local r, g, b, a = color_components(mask.tint)
	if a ~= 1 then return highlight end
	mask.tint = { r, g, b, 0 }
	base.icon = baked
	return nil
end
