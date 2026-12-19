-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods
--
-- See LICENSE.md in the project directory for license information.

local lib = reskins.lib
if lib.settings.get_value("reskins-angels-use-angels-material-colors-pipes") == false then return end
if not (reskins.angels and reskins.angels.triggers.smelting.entities) then return end
if not (reskins.bobs and reskins.bobs.triggers.logistics.entities and mods["boblibrary"]) then return end

reskins.angels.triggers.smelting.pipes_use_material_colors = true
local pair = require("__reskins-library__.internal.pipe-pair")
local current = lib.version.is_same_or_newer(mods["boblibrary"], "2.1.0")
pair("bob-titanium", "angels-titanium", 4, "#995f92")
pair("bob-ceramic", "angels-ceramic", 4, "#ffffff")
pair("bob-tungsten", "angels-tungsten", current and not mods["zzzparanoidal"] and 5 or 4, "#7e5f45")
if current then
	-- Bob's pack skin already has tier 3. Standalone Bob's uses tier 4.
	if not mods["zzzparanoidal"] then pair("bob-brass", "brass", 3, "#f9c854") end
else
	pair("bob-nitinol", "angels-nitinol", 5, "#7664a9")
end
