local bio = require("prototypes.buildings.bio-machines")
local name = "angels-seed-extractor"
local batch = {}
bio.assembler(batch, {
  name = name, icon = "seed-extractor", subgroup = "vegetabilis-b", order = "a",
  socket = bio.socket(name, 5, 25.5, 33.125), size = 3, extension = 1,
  speed = 0.75, energy = "150kW", pollution = 0.03 * 60, machine_sounds = true,
  graphics = {animation = bio.sheet("seed-extractor/seed-extractor", 160, 160, 5, 0.5)},
})
data:extend(batch)
