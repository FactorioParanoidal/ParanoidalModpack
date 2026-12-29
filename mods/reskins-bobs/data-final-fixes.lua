-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Bob's Mods
--
-- See LICENSE in the project directory for license information.

-- In Paranoidal, the atlas and the split after IC previews own both jobs.
if mods["zzzparanoidal"] then return end
require("__reskins-bobs__/gfx-c1")

local resolve = require("__reskins-bobs__.prototypes.functions.standalone-artwork")
if mods["reskins-compatibility"] then
	-- Mini Machines, Deadlock and Spaceblock still need the old filenames.
	reskins.bobs.resolve_standalone_artwork = resolve
else
	resolve()
end
