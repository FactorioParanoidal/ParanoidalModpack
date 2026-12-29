-- Resolve New Train SFX (Artanis_Mattias) vs Immersive before assigning the
-- engine, wheels and first brake effect. Doors, squeal and shutdown are independent.
local variants = require("prototypes.variants")
local function use_new(name)
    return settings.startup["paranoidal-sound-" .. name].value == "newtrainsfx2"
end

local train = "__paranoidal-sound__/sound/trains/train/"
local immersive = "__paranoidal-sound__/sound/immersive/train/"
local wheels = {filename = train .. "rail/new_SNG_train_sound_old.ogg", volume = 1}
local ties = variants(train .. "rail/stuk_%d.ogg", 7, 0.5)
local loco_new, cargo_new = use_new("locomotive-ties"), use_new("cargo-ties")
local old_ties
if not loco_new or not cargo_new then old_ties = variants(immersive .. "train-tie-%d.ogg", 6, 0.6) end

return {
    engine = {
        deactivate_sound = variants(immersive .. "train-engine-stop-%d.ogg", 2, 0.5),
        match_speed_to_activity = true,
        sound = use_new("train-engine") and {filename = train .. "motor/CHME3_Disel.ogg", volume = 0.3}
            or variants(immersive .. "train-engine-%d.ogg", 3, 0.5),
    },
    cargo = {
        match_speed_to_activity = true,
        sound = use_new("cargo-wheels") and wheels or variants(immersive .. "train-wheels-%d.ogg", 2, 0.4),
    },
    brakes = use_new("train-brakes") and {{filename = train .. "breaks_sound.ogg", volume = 1}}
        or variants(immersive .. "train-breaks-%d.ogg", 5, 0.3),
    locomotive_ties = loco_new and ties or old_ties,
    cargo_ties = cargo_new and ties or old_ties,
    -- Fluid/artillery wagons only have the New Train SFX alternatives.
    working_sound = wheels,
    stuk_sounds = ties,
}
