-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library. See LICENSE.md for license information.

if reskins.bobs and reskins.bobs.triggers.assembly.entities == false then return end
if reskins.angels and reskins.angels.triggers.petrochem.entities == false then return end
if reskins.compatibility then reskins.compatibility.triggers.minimachines.refineries = true end

local lib = reskins.lib
local offset = lib.settings.get_value("reskins-lib-tier-mapping") == "progression-map" and 1 or 0
local refinery = lib.apply_skin.oil_refinery
refinery("oil-refinery", 1 + offset)
for i = 2, 4 do
	refinery("oil-refinery-" .. i, i + offset)
	refinery("angels-oil-refinery-" .. i, i + offset)
end
