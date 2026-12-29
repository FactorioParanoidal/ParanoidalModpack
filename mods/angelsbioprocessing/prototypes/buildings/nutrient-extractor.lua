local bio = require("prototypes.buildings.bio-machines")
local name = "angels-nutrient-extractor"
local batch = {}
bio.assembler(batch, {
  name = name, icon = "nutrient-extractor", subgroup = "vegetabilis-b", order = "d",
  socket = bio.socket(name, 4, -4.375, -13.625), size = 3, extension = 0.5,
  speed = 1, energy = "150kW", pollution = 0.03 * 60,
  graphics = {animation = bio.sheet("nutrient-extractor/nutrient-extractor", 160, 160, 5, 0.5)},
  ports = {bio.port("output", 100, 0, 1)},
})
data:extend(batch)
