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

local function chemical_unit()
	return {
		count = 50, time = 30,
		ingredients = { { "automation-science-pack", 1 }, { "logistic-science-pack", 1 }, { "chemical-science-pack", 1 } },
	}
end

local second = technologies["angels-geode-crystallization-2"]
if not second then
	second = table.deepcopy(first)
	second.name = "angels-geode-crystallization-2"
	second.effects = {}
	data:extend({ second })
end
second.prerequisites = { first.name, slag.name }
second.unit = chemical_unit()

local advanced = "paranoidal-late-gem-processing"
data:extend({ {
	type = "technology",
	name = advanced,
	icon = "__bobplates__/graphics/icons/gems/emerald-5.png",
	icon_size = 32,
	order = "c-b-i4",
	prerequisites = { second.name, polishing.name },
	unit = chemical_unit(),
} })

grinding.prerequisites = { "bob-silicon-processing", "steel-processing" }
cutting.prerequisites = { grinding.name, "automation-2", first.name }

local moves = {}
-- Порядок результатов задан в Angels refining-override-bobgems.lua.
local gems = { "sapphire", "topaz", "ruby", "emerald", "amethyst", "diamond" }
for index, gem in ipairs(gems) do
	local early = gem == "ruby" or gem == "sapphire"
	local raw_gate = early and first.name or second.name
	moves[#moves + 1] = { "angels-ore7-crystallization-" .. index, { raw_gate } }
	moves[#moves + 1] = { "ober-liquify-" .. gem, { raw_gate } }
	local prefix = "bob-" .. gem
	moves[#moves + 1] = { prefix .. "-3", { early and grinding.name or advanced } }
	moves[#moves + 1] = { prefix .. "-4", { early and cutting.name or advanced } }
	moves[#moves + 1] = { prefix .. "-5", { early and polishing.name or advanced } }
end
require("tweaks.technology.unlock-batch").apply(moves, true)
-- Старый ID оставляем для существующих карт; открытия перенесены выше.
obsolete.enabled = false
obsolete.hidden = true
