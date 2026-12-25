local shared = require("mo.shared")
-- Synthesised voice (synth_sounds.py); no film audio. Aggregate tightly so a crowd isn't a choir.
local sound = require("droid-sound")(shared.mod, 0.6)

local s = shared.sounds
data:extend
{
  -- Contacts meeting and parting, and the charge crackling across them: the base game's.
  {
    type = "sound",
    name = s.connect,
    variations = make_sound_variations{filename = "__base__/sound/power-switch-activate", number_of_variations = 3, volume = 0.8},
    aggregation = {max_count = 2, remove = true, count_already_playing = true}
  },
  {type = "sound", name = s.disconnect, filename = "__base__/sound/power-switch-deactivate.ogg", volume = 0.6},
  {
    type = "sound",
    name = s.charge,
    variations = make_sound_variations{filename = "__base__/sound/robot-charging", number_of_variations = 7, volume = 1.2},
    aggregation = {max_count = 2, remove = true, count_already_playing = true}
  },
  -- His scanner finding a contaminant; his gasp; the siren that rises from his head.
  sound(s.scan, "voice/scan", 2, 0.55),
  sound(s.gasp, "voice/gasp", 3, 0.7, 1, {0.95, 1.05}),
  sound(s.siren, "voice/siren", 1, 0.5),
  -- "Huh?" at something new; "Hm…" deciding to leave his line; angry chattering at stubborn dirt.
  sound(s.huh, "voice/huh", 3, 0.7, 1, {0.95, 1.05}),
  sound(s.hm, "voice/hm", 2, 0.6),
  sound(s.grumble, "voice/grumble", 4, 0.6, 1, {0.95, 1.08}),
  -- The primal scream of a cleaner who has been made dirty.
  sound(s.scream, "voice/scream", 2, 0.75),
  sound(s.all_clean, "voice/all-clean", 2, 0.55),
  -- "M-O." His name, which is all he says when he introduces himself.
  sound(s.name, "voice/name", 3, 0.75, 1, {0.97, 1.03}),
  sound(s.warble, "voice/warble", 4, 0.5, 1, {0.95, 1.05}),
  sound(s.whoa, "voice/whoa", 2, 0.7),
  sound(s.low_battery, "voice/low-battery", 1, 0.55),
  sound(s.yelp, "voice/yelp", 3, 0.7, 1, {0.95, 1.08}),
  sound(s.gotcha, "voice/gotcha", 2, 0.7),
  -- Machine noises: the bin sucking an item in, a part breaking off a wreck, the bin emptied into a chest.
  sound(s.pickup, "machine/pickup", 3, 0.6, 2),
  sound(s.clank, "machine/clank", 3, 0.6, 2, {0.9, 1.1}),
  sound(s.unload, "machine/unload", 2, 0.6, 2)
}
