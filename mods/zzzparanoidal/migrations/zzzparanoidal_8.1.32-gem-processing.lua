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
		-- The bio migration sorted before this grant. Only reconsider lines that
		-- actually depend on the gem technology, with all this force's parents paid.
		for _, colour in ipairs({"green", "yellow", "purple", "orange"}) do
			local line = tech["paranoidal-bio-artifacts-" .. colour]
			if line and not line.researched and line.prerequisites[late.name] then
				local ready = true
				for _, parent in pairs(line.prerequisites) do
					if not parent.researched then ready = false; break end
				end
				if ready then line.researched = true end
			end
		end
	end
end
