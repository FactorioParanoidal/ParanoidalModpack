-- Pack-owned shortcut for the pack-owned demotion tool.
-- Shortcuts-ick 1.1 generated a shortcut for every selection tool of other mods; 2.0 removed it.
-- Paranoidal Beta 8 relied on it for its own tools, so it is restored for those tools only.
local paranoidal_tools = {
	"hero_downgrade", -- zzzparanoidal: demote HeroTurretRedux turrets
}

for _, name in ipairs(paranoidal_tools) do
	local tool = data.raw["selection-tool"][name]
	local exists = false
	for _, shortcut in pairs(data.raw["shortcut"]) do
		if shortcut.action == "spawn-item" and shortcut.item_to_spawn == name then
			exists = true
			break
		end
	end
	if tool and not exists then
		-- A shortcut can only spawn an item with the "spawnable" flag.
		tool.flags = tool.flags or {}
		local spawnable = false
		for _, flag in pairs(tool.flags) do
			if flag == "spawnable" then spawnable = true end
		end
		if not spawnable then table.insert(tool.flags, "spawnable") end

		data:extend({{
			type = "shortcut",
			name = name,
			order = tool.order,
			action = "spawn-item",
			localised_name = {"item-name." .. name},
			item_to_spawn = name,
			style = "default",
			icon = tool.icon,
			icon_size = tool.icon_size,
			icons = tool.icons and table.deepcopy(tool.icons),
			small_icon = tool.icon,
			small_icon_size = tool.icon_size,
			small_icons = tool.icons and table.deepcopy(tool.icons)
		}})
	end
end
