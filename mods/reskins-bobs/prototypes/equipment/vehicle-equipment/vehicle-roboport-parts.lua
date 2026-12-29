-- Copyright (c) 2024 Kirazy. See LICENSE.
if not (reskins.bobs and reskins.bobs.triggers.vehicle_equipment.equipment) then return end

local apply = require("__reskins-bobs__.prototypes.functions.roboport-parts")
apply("bob-vehicle-roboport-", "utility")
