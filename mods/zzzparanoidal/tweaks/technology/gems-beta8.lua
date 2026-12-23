-- Рубин и сапфир доступны до химической науки; остальные камни ждут катализатора.
if not mods["bobplates"] or not mods["angelsrefining"] then return end
local technologies = data.raw.technology
local first = technologies["angels-geode-crystallization-1"]
local slag = technologies["angels-slag-processing-2"]
local grinding = technologies["bob-grinding"]
local cutting = technologies["bob-gem-processing-2"]
local polishing = technologies["bob-gem-processing-3"]
local obsolete = technologies["bob-gem-processing-1"]
if not first or not slag or not grinding or not cutting or not polishing or not obsolete then return end
local research = require("tweaks.technology.finite-research")
local second = technologies["angels-geode-crystallization-2"]
local advanced = "paranoidal-late-gem-processing"
-- Moving grants is global. Do not remove the old sources when a receiving
-- branch cannot be installed or its ID already belongs to a different mod.
if technologies[advanced] then return end
for _, tech in ipairs({first, slag, grinding, cutting, polishing, second or first}) do
	if tech.hidden or tech.enabled == false or tech.max_level == "infinite" then return end
end
local grind_parents = {"bob-silicon-processing", "steel-processing"}
local cut_parents = {grinding.name, "automation-2", first.name}
local cost = research.unit(50, 30, 3)
if not research.available(grinding.name, grind_parents) or not research.available(cutting.name, cut_parents)
	or not research.available(advanced, nil, cost) then return end
if not second then
	second = table.deepcopy(first)
	second.name = "angels-geode-crystallization-2"
	second.effects = {}
	data:extend({ second })
end
research.apply(second.name, {first.name, slag.name}, cost)

data:extend({ {
	type = "technology",
	name = advanced,
	icon = "__bobplates__/graphics/icons/gems/emerald-5.png",
	icon_size = 32,
	order = "c-b-i4",
	prerequisites = { second.name, polishing.name },
	unit = cost,
} })

grinding.prerequisites, cutting.prerequisites = grind_parents, cut_parents

local moves = {}
for _, stone in ipairs(require("tweaks.gem-tiers")) do
	local gem, early = stone.name, stone.early
	local raw_gate = early and first.name or second.name
	moves[#moves + 1] = { stone.recipe, { raw_gate } }
	moves[#moves + 1] = { "ober-liquify-" .. gem, { raw_gate } }
	local prefix = "bob-" .. gem
	moves[#moves + 1] = { prefix .. "-3", { early and grinding.name or advanced } }
	moves[#moves + 1] = { prefix .. "-4", { early and cutting.name or advanced } }
	moves[#moves + 1] = { prefix .. "-5", { early and polishing.name or advanced } }
end
require("tweaks.technology.unlock-batch").apply(moves, true)
-- Сторонний потребитель или оставшийся эффект требует прежнего исследования.
research.retire({obsolete.name})
