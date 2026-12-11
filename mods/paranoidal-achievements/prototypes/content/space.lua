-- Rocket silo construction, space science and ERP shuttles.
local lib = require("prototypes.content.lib")

return lib.list(
  {id = "excavation", kind = "build", item = "rsc-excavation-site"},
  {id = "stargazer", kind = "research", technology = "space-telescope-research-21"},
  {id = "shuttle", kind = "produce", item = "space-shuttle", amount = 1}
)
