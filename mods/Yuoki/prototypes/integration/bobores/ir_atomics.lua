if not mods.bobores then return end

-- Refining may supply ores whose map generation is off. Test the actual
-- product as well; enabling both integrations still registers each pair once.
local atomics = yi.lib.recipe.atomics
local function enabled(suffix)
	local setting = settings.startup["bobmods-ores-enable" .. suffix]
	return setting and setting.value
end
for _, row in ipairs({
	{"bauxite", "bob-bauxite-ore", 20}, {"cobaltore", "bob-cobalt-ore", 10},
	{"goldore", "bob-gold-ore", 10}, {"leadore", "bob-lead-ore", 20},
	{"nickelore", "bob-nickel-ore", 20}, {"quartz", "bob-quartz", 20},
	{"rutile", "bob-rutile-ore", 20}, {"silverore", "bob-silver-ore", 20},
	{"tinore", "bob-tin-ore", 20}, {"tungstenore", "tungsten-ore", 10},
	{"zincore", "bob-zinc-ore", 20}, {"thoriumore", "bob-thorium-ore", 10},
}) do
	if (mods.angelsrefining or enabled(row[1])) and data.raw.item[row[2]] then
		atomics.recipes_make_item(row[2], 32, row[3], 1)
	end
end

if enabled("waterores") and data.raw.fluid["bob-lithia-water"] then
	atomics.recipes_make_fluid("bob-lithia-water", 32, 80, 1)
end
