-- Shared by data and control. These are atlas positions, not the filtered list in a particular game.
local M = {
	categories = {"a", "b", "c", "d", "e", "f", "g", "h", "i"},
	factions = {"neutral", "acid", "laser", "fire", "inferno", "wasp", "spawner", "electric", "physical", "troll",
		"poison", "suicide", "nuclear", "energy-thief", "fast", "juggernaut", "arachnids", "piercing", "explosive"},
}

function M.sprite(key)
	return "pd-tpg-" .. key
end

function M.sprites()
	local sprites = {}
	local function add(key, index)
		sprites[#sprites + 1] = {
			type = "sprite", name = M.sprite(key), flags = {"gui-icon"},
			filename = "__zzzparanoidal__/graphics/turret-priority-symbols.png",
			x = index % 5 * 96, y = math.floor(index / 5) * 96, size = 96, scale = 36 / 96,
		}
	end
	add("all", 0) -- Cell 10 repeats the same icon.
	for i, key in ipairs(M.categories) do add("cat-" .. key, i) end
	for i, key in ipairs(M.factions) do add("fac-" .. key, 10 + i) end
	return sprites
end

return M
