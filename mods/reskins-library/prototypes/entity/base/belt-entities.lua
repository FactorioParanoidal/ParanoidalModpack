-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library
--
-- See LICENSE in the project directory for license information.

if reskins.bobs and reskins.bobs.triggers.logistics.entities == false then return end

local skin = reskins.lib.apply_skin
local get = reskins.lib.settings.get_value
local reskin = get("reskins-lib-customize-tier-colors")
local labels = get("reskins-bobs-do-belt-entity-tier-labeling") == true
if reskin == false and not labels then return end

for tier, prefix in ipairs({ "", "fast-", "express-" }) do
	skin.transport_belt(prefix .. "transport-belt", tier, nil, labels, tier > 1, reskin)
	skin.underground_belt(prefix .. "underground-belt", tier, nil, labels, reskin)
	skin.splitter(prefix .. "splitter", tier, nil, labels, reskin)
end
