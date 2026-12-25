-- Only defer work covered by Prismatic's Base/Bob adapters in this pack.
-- A missing belt must not suppress a standalone technology skin.
local owner = {}
if mods["zzzparanoidal"] and mods["prismatic-belts"] then
	if not mods["periodic-madness"] then
		owner[1], owner[2], owner[3] = "transport-belt", "fast-transport-belt", "express-transport-belt"
	end
	if mods["boblogistics"] then
		local current = reskins.lib.version.is_same_or_newer(mods["boblibrary"], "2.1.0")
		owner[0] = "bob-basic-transport-belt"
		owner[4] = current and "turbo-transport-belt" or "bob-turbo-transport-belt"
		owner[5] = "bob-ultimate-transport-belt"
	end
end
return function(tier, name)
	local id = owner[tier]
	if not id or (name and name ~= id) then return false end
	local belt = data.raw["transport-belt"][id]
	return belt and belt.belt_animation_set and belt.belt_animation_set.animation_set ~= nil
end
