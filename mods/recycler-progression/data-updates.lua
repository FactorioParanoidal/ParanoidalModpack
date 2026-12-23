local final = require("prototypes.tiers").final
local item = data.raw.item[final.name]
item.icon, item.icons, item.icon_size, item.order = final.icon, nil, 64, final.order

-- Keep every unrelated prerequisite and all native Recycler unlocks.
local recycling_tech = data.raw.technology[final.technology]
local prerequisites, linked = {}, false
for _, name in ipairs(recycling_tech.prerequisites or {}) do
  if name ~= final.previous or not linked then prerequisites[#prerequisites + 1] = name end
  if name == final.previous then linked = true end
end
if not linked then prerequisites[#prerequisites + 1] = final.previous end
recycling_tech.prerequisites = prerequisites
-- Paranoidal decision: original mod cost (500) instead of Quality's 5000.
-- Other technologies may share the same research definition.
if recycling_tech.unit and not recycling_tech.unit.count_formula then
  recycling_tech.unit = table.deepcopy(recycling_tech.unit)
  recycling_tech.unit.count = final.count
end
recycling_tech.localised_name = {"technology-name.recycler-4"}
recycling_tech.localised_description = {"technology-description.recycler-4"}
