local bio = require("prototypes.buildings.bio-machines")
local name = "angels-bio-hatchery"
local stem = "bio-hatchery/bio-hatchery-"
bio.furnace({
  name = name, icon = "bio-hatchery", subgroup = "alien-a", order = "c",
  socket = bio.socket(name, 4, -4.125, 36.625), extension = 0.25, energy = "150kW", results = 3,
  message = "cant_insert.angels-hatchery-limitation",
  graphics = {
    animation = {layers = {bio.sheet(stem .. "shadow", 160, 160, 1), bio.sheet(stem .. "off", 160, 160, 1)}},
    working_visualisations = {{animation = bio.sheet(stem .. "animation", 160, 160, 5, 0.35)}},
  },
})
