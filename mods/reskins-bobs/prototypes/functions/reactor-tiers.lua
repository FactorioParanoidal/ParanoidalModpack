-- Copyright (c) 2024 Kirazy. See LICENSE.
-- Reactor order, not heat exchanger order (those materials start at tier 2).
local reactors = { materials = { "aluminum-invar", "silver-titanium", "gold-copper" } }

-- Technologies select fuel by startup settings at updates, independently
-- of any edits to the public reactor index after the initial entity pass.
function reactors.fuels(revamp)
	if revamp ~= true then return "uranium", "uranium" end
	local blue = reskins.lib.settings.get_value("bobmods-plates-bluedeuterium") == true
	return "thorium", blue and "deuterium-blue" or "deuterium-pink"
end

return reactors
