-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Compatibility
--
-- See LICENSE in the project directory for license information.

-- Core functions
require("prototypes.functions.functions")

-- Mods
require("prototypes.mods.aai-loaders")
require("prototypes.mods.classic-beacon")
require("prototypes.mods.classic-mining-drill")
require("prototypes.mods.loaderredux")
require("prototypes.mods.semi-classic-mining-drill")
require("prototypes.mods.vanilla-loaders-hd")
require("prototypes.mods.deadlockblackrubberbelts")

-- No guest mod or no Angel's skins: skip importing the whole machinery family.
if not (mods["extendedangels"] and reskins.angels) then return end
if reskins.angels.triggers.bioprocessing.entities then
	require("prototypes.mods.extendedangels.arboretum")
	require("prototypes.mods.extendedangels.bioprocessor")
	require("prototypes.mods.extendedangels.butchery")
	require("prototypes.mods.extendedangels.composter")
	require("prototypes.mods.extendedangels.field")
	require("prototypes.mods.extendedangels.hatchery")
	require("prototypes.mods.extendedangels.nutrient-extractor")
	require("prototypes.mods.extendedangels.press")
	require("prototypes.mods.extendedangels.refugium-biter")
	require("prototypes.mods.extendedangels.refugium-fish")
	require("prototypes.mods.extendedangels.refugium-puffer")
	require("prototypes.mods.extendedangels.seed-extractor")
	require("prototypes.mods.extendedangels.tree-generator")
end
-- Warehouses use the separate storage trigger, even without bioprocessing.
require("prototypes.mods.extendedangels.warehouse")
