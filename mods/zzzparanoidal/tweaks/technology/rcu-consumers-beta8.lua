-- Beta 8 normal: доказанные RCU-потребители, без изменения механик/характеристик.
local patch = {
	-- Beta 8: два этих предка. Extended Angels 2.0 добавил отключённый bob-zinc-processing,
	-- заперев биокристаллы и модуль IV. Сам цинк/модули и прочие поля не меняются.
	["angels-bio-refugium-butchery-2"] = {
		prerequisites = { "angels-bio-refugium-butchery-1", "angels-bio-refugium-hatchery" },
	},
	["atomic-bomb"] = {
		prerequisites = { "military-4", "rocketry", "nuclear-fuel-reprocessing", "uranium-processing", "nuclear-power", "rocket-control-unit" },
	},
	["rocket-silo"] = {
		prerequisites = { "concrete", "rocket-fuel", "utility-science-pack", "speed-module-3", "productivity-module-3", "bob-advanced-processing-unit", "bob-nitinol-processing", "bob-heat-shield", "bob-rtg", "bob-battery-3", "bob-radar-5", "rocket-control-unit" },
	},
	spidertron = {
		prerequisites = { "military-4", "rocketry", "radar", "bob-rtg", "bob-tankotron", "rocket-control-unit" },
	},
}
-- RSC owns the switch from the silo to its excavation kit. Science foundation
-- owns the satellite move (or keeps it here for the launch trigger). Neither
-- decision can be reconstructed from a fixed list of Beta 8 effects.
if mods["angelsindustries"] and angelsmods.industries.tech then
	patch["rocket-silo"] = nil
else
	-- The pack requires standard drills, not the optional area series. Keep
	-- the Beta 8 gate in its original position unless that series is off.
	local area = settings.startup["bobmods-mining-areadrills"]
	if not area or area.value then
		local parents = patch["rocket-silo"].prerequisites
		table.insert(parents, #parents, "bob-area-drills-3")
	end
end
local research = require("tweaks.technology.finite-research")
local silo
for name, fields in pairs(patch) do
	local installed = research.apply(name, fields.prerequisites)
	if name == "rocket-silo" then silo = installed end
end
if silo and not silo.hidden and silo.enabled ~= false then
	local grants = {"rocket-part", "bob-rocket-engine", "cargo-landing-pad"}
	local kit = data.raw.recipe["rsc-excavation-site"]
	local original = data.raw.recipe["rocket-silo"]
	-- A hidden silo alone is not evidence that RSC transferred this grant
	-- here. Preserve a different owner's choice, including a moved unlock.
	if kit and not kit.hidden and original and original.hidden then
		for _, effect in ipairs(silo.effects or {}) do
			if effect.type == "unlock-recipe" and effect.recipe == kit.name then
				table.insert(grants, 1, kit.name)
				break
			end
		end
	end
	require("tweaks.technology.unlock-batch").regroup({{silo.name, grants}})
end
