-- Copyright (c) 2024 Kirazy. See LICENSE in the project directory.
if not mods["deadlock-beltboxes-loaders"] then return end
local deadlock = require("__reskins-compatibility__.prototypes.functions.deadlock")
local type_names = { "item", "tool", "module", "capsule", "ammo" }

for name in pairs(data.raw.item) do
	-- Preserve the original unanchored removal, including nested stacks.
	if name:find("deadlock-stack-", 1, true) then
		local base = name:gsub("deadlock%-stack%-", "")
		if not base:find("science-pack", 1, true) then
			for _, kind in ipairs(type_names) do
				local item = data.raw[kind][base]
				if item then
					deadlock.stack(item)
					break
				end
			end
		end
	end
end
