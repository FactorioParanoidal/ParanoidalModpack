local util = require("util")

local make_layered_icon = require("icon")

-- Wide and regular cranes are registered consecutively. Only crane unlocks
-- are added between them, never a new unlock of the source inserter.
local last_source, last_parent
local function get_parent_technology(recipe_name)
	if recipe_name == last_source then return last_parent end
	last_source, last_parent = recipe_name, nil
	for _, technology in pairs(data.raw.technology) do
		if (technology.enabled or technology.enabled == nil) and technology.effects then
			for _, effect in pairs(technology.effects) do
				if effect.type == "unlock-recipe" and effect.recipe == recipe_name then
					last_parent = technology.name
					return last_parent
				end
			end
		end
	end
	return nil
end

local function setup_crane_tech(itemName, newName)
	local parent_tech_name = get_parent_technology(itemName)
	--log(itemName.. " is unlocked by " .. parent_tech_name)
	if parent_tech_name then
		local tech_name = "technology-" .. parent_tech_name .. "-crane"
		local technology = data.raw["technology"][tech_name]
		if not technology then
			technology = util.table.deepcopy(data.raw["technology"][parent_tech_name])
			technology.name = tech_name
			-- The parent's own name would make both technologies look the same.
			technology.localised_name = nil
			technology.localised_description = nil
			make_layered_icon(technology,true)
			technology.effects = {}
			if technology.unit and technology.unit.count then
				technology.unit.count = technology.unit.count * 2
			end
			technology.prerequisites = {
				"railway",
				parent_tech_name
			}
			data:extend({technology})
		end
		table.insert(
			technology.effects,
			{
				type = "unlock-recipe",
				recipe = newName
			}
		)
	end
end

return setup_crane_tech
