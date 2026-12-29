local bio = require("prototypes.buildings.bio-machines")
local name = "angels-composter"
bio.furnace({
  name = name, icon = "composter", subgroup = "vegetabilis-b", order = "b",
  socket = bio.socket(name, 5, 31.5, 27.75), categories = {"angels-bio-void"},
  energy = "30kW", results = 1, message = "cant_insert.angels-composter-limitation",
  graphics = {animation = bio.sheet("composter/composter", 160, 160, 1)},
})
