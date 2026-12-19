-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Bob's Mods
--
-- See LICENSE in the project directory for license information.

local triggers = reskins.internal.feature_triggers("reskins-bobs", {
	assembly = "bobassembly", greenhouse = "bobgreenhouse", electronics = "bobelectronics",
	enemies = "bobenemies", equipment = "bobequipment", logistics = "boblogistics",
	mining = "bobmining", modules = "bobmodules", plates = "bobplates", ores = "bobores",
	power = "bobpower", revamp = "bobrevamp", technology = "bobtech",
	vehicle_equipment = "bobvehicleequipment", warfare = "bobwarfare",
})

local get = reskins.lib.settings.get_value
for _, key in ipairs({ "accumulators", "poles", "steam", "fluidgenerator", "heatsources", "nuclear", "solar" }) do
	triggers.power[key] = get("bobmods-power-" .. key)
end

-- AAI performs the final edits to this assembler when Angel's Refining is present.
triggers.assembly.burner_assembling_machine_is_small = get("bobmods-assembly-burner")
if mods["aai-industry"] and mods["angelsrefining"] then
	triggers.assembly.burner_assembling_machine_is_small = false
end

return triggers
