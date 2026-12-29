local bio = require("prototypes.buildings.bio-machines")
local name = "angels-bio-processor"
local socket = bio.socket(name, 3, -11.5, -30.875)
local stem = "bio-processor/bio-processor"
local background = bio.sheet(stem .. "-bg", 224, 224, 1, 0.5)
background.repeat_count = 25

local batch = {}
bio.assembler(batch, {
  name = name, icon = "bio-processor", subgroup = "vegetabilis-b", order = "c",
  socket = socket, size = 5, extension = 1, speed = 1, energy = "150kW", pollution = 0.03 * 60,
  graphics = {
    animation = bio.sheet(stem, 224, 224, 5, 0.5),
    working_visualisations = {
      {apply_recipe_tint = "primary", fadeout = true, animation = background},
      {always_draw = true, animation = bio.sheet(stem .. "-trans", 224, 224, 5, 0.5)},
      {apply_recipe_tint = "secondary", fadeout = true, animation = bio.sheet(stem .. "-ani", 224, 224, 5, 0.5)},
    },
  },
})
data:extend(batch)
