if not settings.startup["bobmods-mining-miningdrills"].value then return end
local icon = "__bobmining__/graphics/icons/electric-mining-drill-1.png"
data.raw.item["electric-mining-drill"].icon = icon
data.raw["mining-drill"]["electric-mining-drill"].icon = icon
require("prototypes.materials").drills(false)
