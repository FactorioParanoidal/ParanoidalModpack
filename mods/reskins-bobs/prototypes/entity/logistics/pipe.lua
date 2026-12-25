-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Bob's Mods
--
-- See LICENSE in the project directory for license information.

if not (mods["boblogistics"] and reskins.bobs and reskins.bobs.triggers.logistics.entities) then return end

local lib = reskins.lib
local pair = require("__reskins-library__.internal.pipe-pair")
local legacy = lib.version.is_older(mods["boblibrary"], "2.1.0")
-- Beta 8's menu keeps the earlier brass/tungsten tiers on both pipe variants.
local classic_tiers = legacy or mods["zzzparanoidal"]
if lib.tiers.is_pipe_tier_labeling_enabled then
	lib.tiers.add_tier_labels_to_prototype_by_name(1, "pipe", "pipe")
	lib.tiers.add_tier_labels_to_prototype_by_name(1, "pipe-to-ground", "pipe-to-ground")
	-- Bob 2.1 retains the ceramic entities. Keep their geometry and the pack's icon remap.
	if not legacy and classic_tiers and data.raw.pipe["bob-ceramic-pipe"] and data.raw["pipe-to-ground"]["bob-ceramic-pipe-to-ground"] then
		lib.tiers.add_tier_labels_to_prototype_by_name(4, "bob-ceramic-pipe", "pipe")
		lib.tiers.add_tier_labels_to_prototype_by_name(4, "bob-ceramic-pipe-to-ground", "pipe-to-ground")
	end
end

pair("bob-copper", "copper", 1, "#d45539")
pair("bob-bronze", "bronze", 2, "#b09954")
pair("bob-steel", "steel", 2, "#877c76")
pair("bob-plastic", "plastic", 3, "#0078ff")
pair("bob-aluminium", "aluminum", 3, "#b3b7b9")
pair("bob-brass", "brass", classic_tiers and 3 or 4, "#f9c854")
pair("bob-titanium", "titanium", 4, "#adadb2")
pair("bob-tungsten", "tungsten", classic_tiers and 4 or 5, "#3b3b3b")
pair("bob-copper-tungsten", "copper-tungsten", 5, "#99593d")
if legacy then
	pair("bob-stone", "stone", 1, "#cfcfcf")
	pair("bob-ceramic", "ceramic", 4, "#8f7967")
	pair("bob-nitinol", "nitinol", 5, "#706f6b")
end
