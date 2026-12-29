local util = require("util")

local make_layered_icon = require("data.icon")

-- Index only the current sources, once, before the first crane unlock is added.
-- Preserve the first enabled provider in the original technology order.
local parents = {}
local function index_parents()
	local wanted = {}
	for _, pair in ipairs(require("cranes")) do
		if not pair[4] or mods[pair[4]] then wanted[pair[1]] = true end
	end
	for name, tech in pairs(data.raw.technology) do
		if tech.enabled ~= false and tech.effects then
			for _, effect in ipairs(tech.effects) do
				if effect.type == "unlock-recipe" and wanted[effect.recipe] then
					parents[effect.recipe], wanted[effect.recipe] = name, nil
					if not next(wanted) then return end
				end
			end
		end
	end
end
index_parents()

local function setup_crane_tech(itemName, newName)
	local parent_tech_name = parents[itemName]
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
			technology.prerequisites = {"railway"}
			if parent_tech_name ~= "railway" then technology.prerequisites[2] = parent_tech_name end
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
