-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods
--
-- See LICENSE.md in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not (reskins.angels and reskins.angels.triggers.refining.items) then
	return
end

-- Refining reads the current plate icons after the Smelting pass.
require("__reskins-angels__/prototypes/functions/smelting-icons").crushed_plates()
