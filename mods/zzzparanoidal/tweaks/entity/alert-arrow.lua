-- util.color handles unsupported lengths, but not non-hex digits in a supported length.
local tint = settings.startup["baa-arrow-tint"].value:match("^#?(%x+)$")
data.raw["utility-sprites"]["default"].alert_arrow = {
  filename = "__zzzparanoidal__/graphics/location-arrow.png",
  size = 96,
  scale = settings.startup["baa-arrow-scale"].value,
  flags = {"gui-icon"},
  tint = util.color(tint or "FFFFFF")
}

