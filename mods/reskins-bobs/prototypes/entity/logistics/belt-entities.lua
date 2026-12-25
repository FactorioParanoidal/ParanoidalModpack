-- Copyright (c) 2025 Kirazy
-- Part of Artisanal Reskins: Bob's Mods
--
-- See LICENSE in the project directory for license information.

if reskins.bobs and reskins.bobs.triggers.logistics.entities == false then return end

local lib = reskins.lib
local labels = lib.settings.get_value("reskins-bobs-do-belt-entity-tier-labeling") == true
local turbo = lib.version.is_same_or_newer(mods["boblibrary"], "2.1.0") and "turbo-" or "bob-turbo-"
-- Library coordinates the running belt with Prismatic; related structures
-- still need their own skin, icon, particles and remnants.
local function apply(prefix, tier)
	lib.apply_skin.transport_belt(prefix .. "transport-belt", tier, nil, labels, tier > 0)
	lib.apply_skin.underground_belt(prefix .. "underground-belt", tier, nil, labels)
	lib.apply_skin.splitter(prefix .. "splitter", tier, nil, labels)
end

apply("bob-basic-", 0)
apply(turbo, 4)
apply("bob-ultimate-", 5)
