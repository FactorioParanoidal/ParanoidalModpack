local bio = require("prototypes.buildings.bio-machines")
local name = "angels-bio-butchery"
bio.furnace({
  name = name, icon = "bio-butchery", subgroup = "alien-a", order = "b",
  socket = bio.socket(name, 0, 5.5, -40), extension = 0.25, energy = "150kW", results = 3,
  message = "cant_insert.angels-butchery-limitation",
  graphics = {animation = {layers = {bio.sheet("bio-butchery/bio-butchery", 160, 160, 6, 0.5)}}},
})
