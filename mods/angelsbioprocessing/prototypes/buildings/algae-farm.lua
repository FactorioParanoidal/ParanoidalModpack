local series = require("__angelsrefining__/prototypes/buildings/machine-series")
local root = "__angelsbioprocessinggraphics__/graphics/"
local id = "angels-algae-farm"

local function graphics()
  return {
    animation = {
      filename = root .. "entity/algae-farm/algae-farm.png", width = 288, height = 288,
      line_length = 6, frame_count = 36, shift = {0, 0}, animation_speed = 0.4,
    },
    working_visualisations = {{
      animation = {
        filename = root .. "entity/algae-farm/water-splash.png", line_length = 5, frame_count = 10,
        width = 92, height = 99, scale = 0.4, shift = {-1.4, 0}, animation_speed = 0.2, run_mode = "forward",
      },
      light = {intensity = 0.4, size = 6},
    }},
  }
end

local tiers = {}
for i, energy in ipairs({"100kW", "125kW", "150kW", "175kW"}) do
  local speed = i / 2
  local categories = {"angels-bio-processing"}
  for tier = 2, i do categories[tier] = "angels-bio-processing-" .. tier end
  tiers[i] = {
    order = "a[algae]-" .. string.char(96 + i), slots = 2, categories = categories,
    speed = speed, energy = energy, pollution = -100 / 3 * speed,
  }
end
series.register({
  name = id, subgroup = "angels-bio-processing-buildings-nauvis-a", tiers = tiers,
  icon = root .. "icons/algae-farm.png", icon_size = 32, tint = angelsmods.bioprocessing.number_tint,
  size = 7, default_mask = true, connectors = {{6, 97, -51.375}},
  graphics = graphics, sound = "__base__/sound/chemical-plant.ogg",
  ports = function() return {series.port("input", 1000, 0, -3), series.port("input", 1000, 0, 3)} end,
})
for i = 1, #tiers do
  angelsmods.functions.allow_bio_productivity(i == 1 and id or id .. "-" .. i)
end
