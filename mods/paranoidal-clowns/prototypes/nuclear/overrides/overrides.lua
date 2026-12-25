local CF = clowns.functions
local grades = require("prototypes.nuclear.grades")
local bomb = data.raw.recipe["atomic-bomb"]
bomb.icon, bomb.icon_size = nil, nil
bomb.icons =
{
	{
		icon = "__base__/graphics/icons/atomic-bomb.png",
		icon_size = 64,
	},
	{
		icon = "__base__/graphics/icons/uranium-235.png",
		icon_size = 64,
		--tint = {r = 0.8, g = 0.8, b = 0.8, a = 0.5},
		scale = 0.2, --0.4
		shift = { -10, 10 },
	},

}
local centrifuge = data.raw["assembling-machine"]["centrifuge"]
if centrifuge and centrifuge.ingredient_count and centrifuge.ingredient_count < 5 then
	centrifuge.ingredient_count = 5
end

CF.add_to_table("nuclear-fuel-reprocessing",{type="item",name="angels-plutonium-239",amount=5},"res")
CF.replace_ing("nuclear-fuel-reprocessing","uranium-238",{type="item", name = "uranium-238", amount = 3},"res")

-- Keep the existing reprocessing art until the build applies its menu icons.
local reprocessing = data.raw.recipe["nuclear-fuel-reprocessing"]
if not (reprocessing.icons or reprocessing.icon) then
	reprocessing.icon = "__base__/graphics/technology/nuclear-fuel-reprocessing.png"
	reprocessing.icon_size = 256
end

--REBUILD NUCLEAR POWER TECHNOLOGY
local basic_grades = {}
for _, grade in ipairs(grades) do
	if not grade.centrifuge then basic_grades[#basic_grades + 1] = grade.recipe end
end
CF.add_unlocks("uranium-processing", basic_grades)
CF.add_unlocks("nuclear-power", {"nuclear-reactor", "uranium-fuel-cell", "heat-exchanger", "steam-turbine"})
CF.remove_unlock("uranium-processing","uranium-fuel-cell")
CF.add_prereq("mixed-oxide-fuel", "nuclear-fuel-reprocessing")

if mods["bobpower"] then
	local steam = settings.startup["bobmods-power-steam"]
	if steam and steam.value then
		CF.add_prereq("nuclear-power", "bob-boiler-2")
		CF.add_prereq("nuclear-power", "bob-steam-engine-3")
	end
	if data.raw.technology["bob-cobalt-processing"] then CF.add_prereq("nuclear-power", "bob-cobalt-processing") end
else
	CF.add_unlock("nuclear-power","heat-pipe")
end

if data.raw.item["bob-fission-reactor-equipment-2"] and data.raw.technology["bob-fission-reactor-equipment-2"] then
	CF.add_prereq("thermonuclear-bomb", "bob-fission-reactor-equipment-2")
end
if data.raw.item["bob-advanced-processing-unit"] and data.raw.technology["bob-advanced-processing-unit"] then
	CF.add_prereq("thermonuclear-bomb", "bob-advanced-processing-unit")
end

if mods["bobmodules"] then
	CF.add_prereq("thermonuclear-bomb", "bob-speed-module-5")
	CF.add_prereq("thermonuclear-bomb", "bob-productivity-module-5")
	CF.add_prereq("thermonuclear-bomb", "bob-efficiency-module-5")
	bobmods.lib.tech.add_science_pack("thermonuclear-bomb", "space-science-pack", 1)
end
--CHANGE FEATURES OF URANIUM-238 AND URANIUM-235

data.raw.item["uranium-238"].subgroup = "clowns-uranium-centrifuging"
data.raw.item["uranium-235"].subgroup = "clowns-uranium-centrifuging"
data.raw.item["uranium-238"].localised_name = { "override-item-name.uranium-238" }
data.raw.item["uranium-235"].localised_name = { "override-item-name.uranium-235" }
data.raw.item["uranium-238"].order = "a"
data.raw.item["uranium-235"].order = grades[#grades].item_order
data.raw.item["uranium-238"].icon = nil
data.raw.item["uranium-235"].icon = nil
data.raw.item["uranium-235"].icon_size = nil
data.raw.item["uranium-238"].icon_size = nil
data.raw.item["uranium-238"].icons =
{
	{
		icon = "__base__/graphics/icons/uranium-238.png",
		icon_size = 64,
		icon_mipmaps = 4,
		scale = 0.9
	},
	{
		icon = "__paranoidal-clowns__/graphics/nuclear/icons/0%.png",
		icon_size = 32,
		scale = 1.2,
		shift = { -12, -12 },
	},
}

data.raw.item["uranium-235"].icons =
{
	{
		icon = "__base__/graphics/icons/uranium-235.png",
		icon_size = 64,
		icon_mipmaps = 4,
		scale = 0.9
	},
	-- The 80% label is in the localised name. The old overlay is not shipped.
}
CF.replace_ing("uranium-fuel-cell", "uranium-235", { type = "item", name = grades[2].item, amount = 20 }, "ing")
CF.remove_res("uranium-fuel-cell", "uranium-238", "ing")
--ADD ARTILLERY SHELL RECIPES TO APPROPRIATE TECHS

CF.add_unlock("atomic-bomb", "artillery-shell-nuclear")
CF.add_unlock("thermonuclear-bomb", "artillery-shell-thermonuclear")
CF.add_unlock("atomic-bomb","plutonium-atomic-bomb")
CF.add_prereq("atomic-bomb","nuclear-fuel-reprocessing")

data.raw.item["depleted-uranium-fuel-cell"].subgroup = "clowns-nuclear-cells"
data.raw.item["depleted-uranium-fuel-cell"].order = "b-a"

data.raw.item["uranium-fuel-cell"].subgroup = "clowns-nuclear-cells"
data.raw.item["uranium-fuel-cell"].order = "a-a"

data.raw.recipe["nuclear-fuel-reprocessing"].subgroup = "clowns-nuclear-cells"
data.raw.recipe["nuclear-fuel-reprocessing"].order = "c-a-a"

CF.replace_ing("nuclear-fuel", "uranium-235", { type = "item", name = grades[4].item, amount = 1 }, "ing")

data.raw.item["nuclear-fuel"].order = "a-a"
data.raw.item["nuclear-fuel"].subgroup = "clowns-nuclear-fuels"

CF.replace_ing("uranium-processing", "uranium-ore", { type = "item", name = "uranium-ore", amount = 50 }, "ing")
