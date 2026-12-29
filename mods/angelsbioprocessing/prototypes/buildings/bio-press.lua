local bio = require("prototypes.buildings.bio-machines")
local name = "angels-bio-press"
local batch = {}
bio.assembler(batch, {
  name = name, icon = "bio-press", subgroup = "vegetabilis-b", order = "d",
  socket = bio.socket(name, 4, -4.375, -15.625), size = 3, categories = {"angels-bio-pressing"},
  speed = 1, energy = "150kW", pollution = 0.03 * 60,
  graphics = {animation = bio.sheet("bio-press/bio-press", 160, 160, 5, 0.5)},
  ports = {bio.port("output", 100, 0, 1)},
})
data:extend(batch)
