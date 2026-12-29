-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Compatibility
--
-- See LICENSE in the project directory for license information.

-- Final set of overrides
require("prototypes.functions.overrides-final-fixes")

-- Bio Industries does a lot of work on icons in data-final-fixes
require("prototypes.mods.bio-industries")

-- Mini Machines sets up machines in data-final-fixes
require("prototypes.mods.mini-machines")
-- DeadlockCrating sets up machines in data-final-fixes
require("prototypes.mods.deadlock-crating")

-- Stack items and recipes are generated in data-final-fixes
require("prototypes.mods.deadlock-stacking")
require("prototypes.mods.deadlock-stacking-addons.science-packs")

require("prototypes.mods.angels-smelting-extended.angels-smelting-extended-items")

-- Spaceblock matter furnace is setup in data-final-fixes
require("prototypes.mods.spaceblock")

if not mods["zzzparanoidal"] then
	require("__reskins-compatibility__/gfx-c1")
	-- Mini Machines derives its paths from the original Bob folders. Resolve
	-- the remaining aliases only after it and the other copy passes have run.
	local resolve = reskins.bobs and reskins.bobs.resolve_standalone_artwork
	if resolve then resolve() end
end
