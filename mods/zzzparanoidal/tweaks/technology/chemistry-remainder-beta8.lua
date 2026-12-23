-- Beta 8 normal: отдельная PCP-химия, полимеры и оставшиеся открытия advanced chemistry.
-- После OV.execute. Эффекты существующих технологий и топливные ворота не выравниваем.
if not mods["angelspetrochem"] or not mods["paranoidal-petrochem"] then return end
local pcp = "k-angels-advanced-chemistry-5"
local research = require("tweaks.technology.finite-research")
-- Низкая собственная цена PCP не отменяет более поздних предков из Beta 8.
local installed = research.split({
	[pcp] = {"angels-advanced-chemistry-5", {"technology-name.k-angels-advanced-chemistry"}},
}, {
	[pcp] = {50, 30, 2, {"angels-advanced-chemistry-4"}},
})
local unlocks = require("tweaks.technology.unlock-batch")
if unlocks.active(installed[pcp]) then installed[pcp].order = "" end
local prerequisites = {
	["angels-advanced-chemistry-4"] = {
		"angels-advanced-chemistry-3", "processing-unit", "production-science-pack", "angels-titanium-smelting-1",
	},
	["angels-advanced-chemistry-5"] = {
		"angels-advanced-chemistry-4", "utility-science-pack", "angels-tungsten-smelting-1", "bob-advanced-processing-unit",
	},
	["plastic-abs"] = { "angels-plastic-3", pcp },
	["plastic-pc"] = { "angels-advanced-chemistry-4" },
	["plastic-pmma"] = { "angels-nitrogen-processing-2", "angels-advanced-chemistry-2" },
}
local costs = {
	["plastic-abs"] = research.unit(75, 30, 3), ["plastic-pc"] = research.unit(75, 30, 3),
	["plastic-pmma"] = research.unit(100, 30, 2),
}
if not unlocks.active(installed[pcp]) then
	prerequisites["plastic-abs"], costs["plastic-abs"] = nil, nil
end
local changed = research.batch(prerequisites, costs)
local moves = {
	{ "angels-liquid-toluene", { "angels-advanced-chemistry-3" } },
	{ "angels-liquid-toluene-from-benzene", { "angels-advanced-chemistry-3" } },
	{ "angels-catalyst-metal-yellow", { "angels-advanced-chemistry-4", "angels-advanced-chemistry-5" } },
	{ "angels-liquid-phenol", { "angels-advanced-chemistry-5", pcp } },
	{ "nitrous-oxide-synthesis-1", { pcp } },
	{ "nitrous-oxide-synthesis-2", { pcp } },
	{ "sodium-nitrate-synthesis", { pcp } },
	{ "acrylonitrile-synthesis", { pcp } },
	{ "catalyst-metal-cyan", { pcp } },
}
-- A pre-existing ID alone does not mean the requested PCP split or
-- chemistry gate was installed. Keep both original phenol routes together.
local transfers = {}
for _, move in ipairs(moves) do
	local ready = true
	for _, target in ipairs(move[2]) do
		if (target == pcp and not installed[target]) or (prerequisites[target] and not changed[target]) then
			ready = false
			break
		end
	end
	if ready then transfers[#transfers + 1] = move end
end
unlocks.apply(transfers, true)
