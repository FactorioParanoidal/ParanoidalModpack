-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library
--
-- See LICENSE.md in the project directory for license information.

require("__reskins-library__.internal.internal-icons")
require("__reskins-library__.internal.internal-sprites")

-- Keep an absent optional setting distinct from an explicitly disabled scope.
function reskins.internal.feature_triggers(source, targets)
	local enabled = reskins.lib.settings.is_feature_set_enabled
	local triggers = {}
	for key, target in pairs(targets) do
		triggers[key] = {
			entities = enabled("entities", source, target),
			equipment = enabled("equipment", source, target),
			items = enabled("items-and-fluids", source, target),
			technologies = enabled("technologies", source, target),
		}
	end
	return triggers
end
