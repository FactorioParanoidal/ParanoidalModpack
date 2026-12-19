-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Compatibility
--
-- See LICENSE in the project directory for license information.

-- Add this mod to the reskins function host.
reskins.compatibility.directory = "__reskins-compatibility__"

-- Keep each direction's fire and glow when replacing the idle body.
function reskins.compatibility.set_boiler_structures(entity, structures)
	local pictures = entity.pictures and util.copy(entity.pictures) or {}
	for direction, structure in pairs(structures) do
		local view = pictures[direction] or {}
		view.structure = structure
		pictures[direction] = view
	end
	entity.pictures = pictures
end
