-- Stable tip IDs preserve read status. Each lesson has a self-contained text in
-- locale/*/tips.cfg and an animated diagram using the build's existing icons.
local CATEGORY = "yuoki"
local simulation = require("prototypes.paranoidal.tip-simulation")

-- name, tag, scene, technology that unlocks the tip
local tips = {
	{ "yuoki-intro", "[item=y-res1]", "intro", nil },
	{ "yuoki-solar-dish", "[item=y-stirling-solar-dish]", "solar-dish", "yuoki-solar-dish" },
	{ "yuoki-mf", "[fluid=y-mechanical-force]", "mf-basics", "yuoki-mechanical-force" },
	{ "yuoki-mf-engines", "[item=y-sfe]", "mf-engines", "yuoki-mechanical-force" },
	{ "yuoki-mf-resource", "[item=y-electric-air-heater]", "mf-resource", "yuoki-mechanical-force-2" },
	{ "yuoki-materials", "[item=y-res2]", "materials", "yuoki-materials" },
	{ "yuoki-fabricators", "[item=ye_fassembly1]", "fabricators", "yuoki-materials" },
	{ "yuoki-currencies", "[item=y_rwtechsign]", "currencies", "yuoki-electronics" },
	{ "yuoki-archaeology", "[item=y-dirtwasher]", "archaeology", "yuoki-archaeology" },
	{ "yuoki-transmutation", "[item=y-atomic-constructor]", "transmutation", "yuoki-transmutation" },
	{ "yuoki-chemistry", "[item=y_catalyst_ft]", "chemistry", "yuoki-chemistry" },
	{ "yuoki-crystallization", "[item=y-crystal-seed]", "crystallization", "yuoki-crystallization" },
	{ "yuoki-smelting", "[item=y_smelter]", "smelting", "yuoki-smelting" },
	{ "yuoki-storage", "[item=y_compensator_25]", "storage", "yuoki-accumulators" },
	{ "yuoki-agronomy", "[item=ye_farm]", "agronomy", "yuoki-agronomy" },
	{ "yuoki-research", "[item=yie_science_blue_gen]", "research", "yuoki-research-center" },
	{ "yuoki-alien", "[item=y-quantrinum]", "alien", "yuoki-alien-technology" },
	{ "yuoki-catalysis", "[item=y-crystal-cnd]", "centrifuge", "yuoki-catalytic-centrifuging" },
	{ "yuoki-genetics", "[item=ye_dnasplicer]", "genetics", "yuoki-genetics" },
	{ "yuoki-late-energy", "[item=ye_sturbine]", "heavy", "yuoki-heavy-mf" },
	{ "yuoki-obninsk", "[item=y-obninsk-reactor]", "obninsk", "yuoki-obninsk" },
	{ "yuoki-rheinsberg", "[item=ye_rheinsberg]", "nuclear", "yuoki-rheinsberg" },
	{ "yuoki-sol-ray", "[item=y_alien_solar2]", "sol-ray", "yuoki-solar" },
	{ "yuoki-trade", "[item=y-fame-gen]", "trade", "yuoki-reputation" },
	{ "yuoki-exports", "[item=y-stargate]", "exports", "yuoki-trade" },
	{ "yuoki-reverse-transmutation", "[item=y-unicomp-a2]", "reverse", "yuoki-transmutation-2" },
	{ "yuoki-food-trade", "[item=ye_icemaker]", "food-trade", "yuoki-food-trade" },
	{ "yuoki-defense", "[item=y_turret_laser22f12]", "defense", "yuoki-defense" },
	{ "yuoki-repair", "[item=y-repair-durotal]", "repair", "yuoki-repair" },
	{ "yuoki-armor", "[item=yi_armor_gray]", "armor", "yuoki-armor" },
	{ "yuoki-ultimates", "[item=y_trade_ultimate]", "ultimates", "yuoki-ultimates" },
}

local list = { { type = "tips-and-tricks-item-category", name = CATEGORY, order = "c-y" } }
for index, t in ipairs(tips) do
	local name, tag, scene, technology = t[1], t[2], t[3], t[4]
	local trigger
	if technology then
		trigger = { type = "research", technology = technology }
	else
		-- the first Yuoki research of the player: the solar dish (green science) or mechanical force (blue)
		trigger = { type = "or", triggers = {
			{ type = "research", technology = "yuoki-solar-dish" },
			{ type = "research", technology = "yuoki-mechanical-force" },
		} }
	end
	list[#list + 1] = {
		type = "tips-and-tricks-item",
		name = name,
		category = CATEGORY,
		order = string.format("%02d", index),
		indent = technology and 1 or 0,
		is_title = technology == nil,
		tag = tag,
		simulation = simulation(name, scene),
		starting_status = "locked",
		trigger = trigger,
	}
end
data:extend(list)
