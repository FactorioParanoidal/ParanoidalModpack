
local function default_variations()
	return {
		{filename = "__core__/sound/manual-repair-advanced-1.ogg", volume = 1},
		{filename = "__core__/sound/manual-repair-advanced-2.ogg", volume = 1},
	}
end

local sounds = data.raw["utility-sounds"]["default"]
local repair = sounds and sounds.default_manual_repair

data:extend({
	{
		name = "inventory-repair-manual",
		type = "sound",
		category = "game-effect",
		aggregation = {
			max_count = 1,
			count_already_playing = true,
			remove = true,
		},
		variations = repair and repair.variations and table.deepcopy(repair.variations) or default_variations()
	}
})
