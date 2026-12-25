--REPLACE URANIUM-238 WITH DEPLETED URANIUM FOR MILITARY APPLICATIONS

-- Warfare 2.1 consumes the isotope in the projectile, not the finished bullet.
-- Preserve the source amount and the unprefixed variants if supplied by another mod.
local military = {}
for _, name in ipairs({
	"uranium-rounds-magazine", "uranium-bullet-projectile", "shotgun-uranium-shell",
	"bob-uranium-bullet-projectile", "bob-shotgun-uranium-shell",
	"uranium-cannon-shell", "explosive-uranium-cannon-shell",
}) do
	if data.raw.recipe[name] then
		military[#military + 1] = {
			name = name,
			ingredients = {{ name = "clowns-plate-depleted-uranium", amount = "uranium-238" }},
		}
	end
end
angelsmods.functions.OV.patch_recipes(military)

--update aluminium
if angelsmods.trigger.smelting_products["aluminium"].plate then
	data.raw.recipe["angels-liquid-molten-aluminium-3"].order = "i[liquid-molten-aluminium]-d"
end
--update titanium sponge
if angelsmods.trigger.smelting_products["titanium"].plate then
	data.raw.recipe["angels-sponge-titanium"].icons = angelsmods.functions.add_number_icon_layer(
		angelsmods.functions.get_object_icons("angels-sponge-titanium"),
		1, angelsmods.smelting.number_tint)
	data.raw.recipe["angels-sponge-magnesium-titanium-smelting"].icons = angelsmods.functions.add_number_icon_layer(
		angelsmods.functions.get_object_icons("angels-sponge-titanium"),
		2, angelsmods.smelting.number_tint)
end

-- These consumers load after Clowns. Do not enqueue a disable for their
-- material before they have a chance to register remelting or machine costs.
local magnesium = clowns.trigger.smelting_products.magnesium
if mods["angelsextended-remelting-fixed"] or mods["zzzparanoidal"] then magnesium.plate = true end
if not magnesium.plate then
	angelsmods.functions.OV.disable_recipe({
		"clowns-molten-magnesium-smelting",
		"clowns-plate-magnesium",
	})
	angelsmods.functions.hide({
		"clowns-liquid-molten-magnesium",
		"clowns-plate-magnesium",
	})
end
