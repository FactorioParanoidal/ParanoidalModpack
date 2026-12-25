-- Shared by data and control. Keys are the recording names, values are
-- the maximum mix (before the listener's own volume and game effects slider).
return {
  streets = {
    ["pd-growth-marks"] = 0.30, ["pd-two-cups"] = 0.31, ["pd-switchboard"] = 0.34,
    ["pd-umbrella"] = 0.32, ["pd-kite"] = 0.34, ["pd-dead-letter"] = 0.32,
    ["pd-cinema"] = 0.35, ["pd-runway"] = 0.33, ["pd-whalefall"] = 0.41,
    ["pd-rafts"] = 0.36, ["pd-dancehall"] = 0.36, ["pd-rain-harvest"] = 0.32,
  },
  halls = {
    orrery = 0.43, loom = 0.40, fold = 0.42, abyss = 0.49, flock = 0.42,
    stormwire = 0.46, breath = 0.46, terminus = 0.44, sunwell = 0.40, titan = 0.46,
  },
  details = {
    pendulum = 0.36, ["echo-near"] = 0.28, ["echo-far"] = 0.28, arc = 0.33,
    valve = 0.34, punch = 0.32, lens = 0.28, servo = 0.38,
  },
}
