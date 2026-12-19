if not mods["boblogistics"] then return end
local apply = require("__prismatic-belts__.prototypes.reskins")
local speed = require("__prismatic-belts__.prototypes.defines").belt_sprites
local migration = require("__prismatic-belts__.prototypes.flib-migration")

-- All palettes use the shared layered sheets. Only the running sheet of the
-- basic belt is shortened by Paranoidal; the frozen patch is still the turbo one.
local setting = settings.startup["paranoidal-bob-basic-belt-64-frames"]
local short = mods["zzzparanoidal"] and not (setting and setting.value)
apply("bob-basic-transport-belt", 0, "logistics-0", short and speed.standard or speed.turbo, {
	argb = "D17D7D7D", ice = short and speed.turbo or nil,
})

-- From Bob's 2.1 the unprefixed id is the Bob belt. An older installation
-- can have a separate Space Age or TurboBelt prototype: leave that one alone.
local turbo = { argb = "D1A510E5" }
apply("bob-turbo-transport-belt", 4, "logistics-4", speed.turbo, turbo)
local version = migration.compare(mods["boblibrary"], "2.1.0")
if version and version >= 0 then
	apply("turbo-transport-belt", 4, "logistics-4", speed.turbo, turbo)
end
apply("bob-ultimate-transport-belt", 5, "logistics-5", speed.turbo, { argb = "D116F263" })
