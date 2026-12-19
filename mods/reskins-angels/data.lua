-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods
--
-- See LICENSE.md in the project directory for license information.

-- Core functions
require("prototypes.functions.functions")
require("prototypes.functions.entity-functions")

----------------------------------------------------------------------------------------------------
-- ENTITIES
----------------------------------------------------------------------------------------------------
require("prototypes.entity.petrochem")

-- Angel's Bio-Processing
require("prototypes.entity.bioprocessing.algae-farm")

-- Angel's Petrochem
require("prototypes.entity.petrochem.advanced-chemical-plant")
require("prototypes.entity.petrochem.advanced-gas-refinery")
require("prototypes.entity.petrochem.air-filter")
require("prototypes.entity.petrochem.electric-boiler")
require("prototypes.entity.petrochem.electrolyser")
require("prototypes.entity.petrochem.gas-refinery")
require("prototypes.entity.petrochem.separator")
require("prototypes.entity.petrochem.steam-cracker")
require("prototypes.entity.petrochem.valve")

-- Angel's Refining
require("prototypes.entity.refining.crystallizer")
require("prototypes.entity.refining.electrowinning-cell")
require("prototypes.entity.refining.filtration-unit")
require("prototypes.entity.refining.hydro-plant")
require("prototypes.entity.refining.ore-crusher")
require("prototypes.entity.refining.ore-flotation-cell")
require("prototypes.entity.refining.ore-leaching-plant")
require("prototypes.entity.refining.ore-powderizer")
require("prototypes.entity.refining.ore-refinery")
require("prototypes.entity.refining.ore-sorting-facility")
require("prototypes.entity.refining.salination-plant")
require("prototypes.entity.refining.thermal-extractor")
require("prototypes.entity.refining.washing-plant")

-- Angel's Smelting
require("prototypes.entity.smelting.blast-furnace")
require("prototypes.entity.smelting.casting-machine")
require("prototypes.entity.smelting.chemical-furnace")
require("prototypes.entity.smelting.induction-furnace")
require("prototypes.entity.smelting.ore-processing-machine")
require("prototypes.entity.smelting.pellet-press")
require("prototypes.entity.smelting.powder-mixer")
require("prototypes.entity.smelting.sintering-oven")
require("prototypes.entity.smelting.strand-casting-machine")

-- Angel's Addons - Storage Options
require("prototypes.entity.addons-storage.chests")
require("prototypes.entity.addons-storage.logistics-chests")

-- Items
require("prototypes.items.industries")

----------------------------------------------------------------------------------------------------
-- TECHNOLOGY
----------------------------------------------------------------------------------------------------
require("prototypes.technology.industries")
require("prototypes.technology.petrochem")
require("prototypes.technology.refining")
require("prototypes.technology.smelting")
require("prototypes.technology.addons-storage")
