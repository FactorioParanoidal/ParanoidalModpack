-- Prismatic Belts, Kirazy (MIT). Simple adapters use the moving mask for
-- both icons. A technology can tint its structure separately from its belt.
local argb = require("__reskins-sprite-utils__.colors").from_argb

---@return PrismaticBelts.TransformBeltInputs
return function(mask, technology, structure)
	local inputs = { belt_animation_set = { mask_tint = argb(mask) } }
	if technology then
		inputs.logistics_technology = { name = technology, structure_tint = structure and argb(structure) }
	end
	return inputs
end
