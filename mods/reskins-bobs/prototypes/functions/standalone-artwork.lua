-- The pack resolves these in its late atlas pass. On their own the skins
-- must also resolve copies, but only after Mini Machines has used the original
-- directories to select its own sheets, and Deadlock has constructed stacks.
local aliases = require("__reskins-library__.internal.bob-graphics-aliases")

-- Keep traversal out of recipes, effects, and unrelated entity animations.
-- The named fields also cover copies under new prototype IDs.
local fields = {
	inserter = { "hand_base_picture" },
	roboport = { "base", "base_patch", "base_animation" },
	boiler = { "pictures", "energy_source" },
	corpse = { "animation" },
	beam = { "graphics_set" },
	wall = { "pictures" },
}

return function()
	local paths, seen = {}, {}
	for original, target in pairs(aliases) do
		local owner = target[2]
		if owner == "core" or owner == "base" or mods[owner] then paths[original] = target[1] end
	end

	local function sprites(node)
		if type(node) ~= "table" or seen[node] then return end
		if node.filename then
			local filename = paths[node.filename]
			if filename then node.filename = filename end
			-- A single-sheet sprite is a leaf. Skip its flags, tint and shift.
			if not (node.layers or node.sheets or node.stripes) then return end
		end
		seen[node] = true
		for _, child in pairs(node) do
			if type(child) == "table" then sprites(child) end
		end
	end

	for kind, group in pairs(data.raw) do
		local roots = fields[kind]
		local item = defines.prototypes.item[kind]
		for _, prototype in pairs(group) do
			-- A recipe, explosion, technology or entity can have its own icon
			-- stack copied from an item, even if the original no longer exists.
			local icon = paths[prototype.icon]
			if icon then prototype.icon = icon end
			if type(prototype.icons) == "table" then
				for _, layer in ipairs(prototype.icons) do
					local file = type(layer) == "table" and paths[layer.icon]
					if file then layer.icon = file end
				end
			end
			if item and prototype.pictures then sprites(prototype.pictures) end
			if roots then
				for _, field in ipairs(roots) do sprites(prototype[field]) end
			elseif kind == "sprite" or kind == "animation" then
				sprites(prototype)
			end
		end
	end
end
