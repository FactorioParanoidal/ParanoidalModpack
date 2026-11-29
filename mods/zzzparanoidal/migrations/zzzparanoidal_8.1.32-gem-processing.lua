-- Preserve access for forces that could already produce and polish the late gems.
for _, force in pairs(game.forces) do
	local tech = force.technologies
	local late = tech["paranoidal-late-gem-processing"]
	local crystallization = tech["angels-geode-crystallization-2"]
	local slag = tech["angels-slag-processing-2"]
	local polishing = tech["bob-gem-processing-3"]
	if late and crystallization and crystallization.researched and slag and slag.researched
		and polishing and polishing.researched then
		late.researched = true
	end
end
