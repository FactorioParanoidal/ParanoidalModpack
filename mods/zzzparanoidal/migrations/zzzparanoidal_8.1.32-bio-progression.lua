-- Keep lines that were already craftable before their unlocks were split off.
local moved = { "paranoidal-crystal-enhancement" }
for _, colour in ipairs({ "green", "blue", "yellow", "purple", "orange" }) do
	moved[#moved + 1] = "paranoidal-bio-artifacts-" .. colour
end
for _, force in pairs(game.forces) do
	for _, name in ipairs(moved) do
		local technology = force.technologies[name]
		if technology then
			local ready = true
			for _, parent in pairs(technology.prerequisites) do
				if not parent.researched then ready = false; break end
			end
			if ready then technology.researched = true end
		end
	end
end
