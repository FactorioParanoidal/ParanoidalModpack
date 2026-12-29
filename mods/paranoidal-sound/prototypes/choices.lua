local variants = require("prototypes.variants")
local trains = require("prototypes.trains")
local raw = data.raw
local function selected(name, source)
    return settings.startup["paranoidal-sound-" .. name].value == source
end
local function epic(prefix)
    return variants("__paranoidal-sound__/sound/epic/" .. prefix .. "%d.ogg", 3, 0.6)
end
for _, row in ipairs{
    {"pistol", "gun", "pistol", "light-gunshot-"},
    {"smg", "gun", "submachine-gun", "submachine-gunshot-"},
    {"shotgun", "gun", "shotgun", "pump-shotgun-"},
    {"gun-turret", "ammo-turret", "gun-turret", "gun-turret-gunshot-"},
    {"vehicle-machine-gun", "gun", "vehicle-machine-gun", "gun-turret-gunshot-"},
} do
    if selected(row[1], "EpicWeaponSounds") then raw[row[2]][row[3]].attack_parameters.sound = epic(row[4]) end
end
if selected("grenade", "EpicWeaponSounds") then
    -- Base shares this wrapper with other explosions. Detach only the chosen grenade.
    local grenade = raw.explosion["grenade-explosion"]
    grenade.sound = table.deepcopy(grenade.sound)
    grenade.sound.variations = epic("medium-explosion-")
end
-- Not an overlap: the turret's shot and the beam's working sound have always coexisted.
raw["electric-turret"]["laser-turret"].attack_parameters.sound = epic("laser-")

local locomotive, cargo = raw.locomotive.locomotive, raw["cargo-wagon"]["cargo-wagon"]
locomotive.sound_minimum_speed = 0.1
-- Assign the locomotive first so any shallow copies follow its choice.
-- Detach only a conflicting wagon, whether the whole trigger or just its sound is aliased.
local tie_choices = {}
local function set_ties(prototype, samples)
    local trigger = prototype.drive_over_tie_trigger
    local previous = tie_choices[trigger.sound]
    if previous == samples then return end
    if previous then
        trigger = table.deepcopy(trigger)
        prototype.drive_over_tie_trigger = trigger
    end
    tie_choices[trigger.sound] = samples
    trigger.sound.variations = samples
end
set_ties(locomotive, trains.locomotive_ties)
set_ties(cargo, trains.cargo_ties)
-- These have no Immersive alternative in the old mods, so they are not fake two-way choices.
-- Base aliases the fluid and artillery working sounds. The fluid-wagon
-- wheel replacement is not an implicit change to artillery wheel noise.
local fluid = raw["fluid-wagon"]["fluid-wagon"]
fluid.working_sound = table.deepcopy(fluid.working_sound)
fluid.working_sound.sound = trains.working_sound
for _, kind in ipairs{"fluid-wagon", "artillery-wagon"} do
    set_ties(raw[kind][kind], trains.stuk_sounds)
end
