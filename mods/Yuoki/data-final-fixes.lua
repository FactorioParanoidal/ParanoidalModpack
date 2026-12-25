-- In the build zzzparanoidal handles the shared animation pass after copying variants.
if not mods["zzzparanoidal"] then require("__Yuoki__/gfx-c1") end

-- Late generators register their own recipe IDs (chunks, Bob/Angels ores, blood export).
require("prototypes.paranoidal.chunks") -- N4/F7 chunk items (declared late, see the file)

require("prototypes.integration.bobores._all") -- Integration - Bob's Ores (atomics)
require("prototypes.integration.angels._all") -- Integration - Angel's (atomics icons, Angels ores atomics)

require("prototypes.paranoidal.atomics")
require("prototypes.paranoidal.build-links")
require("prototypes.paranoidal.armor") -- YI suits and walkers improve the build's power armor

require("prototypes.paranoidal.energy-quality") -- quality machines: more power, not more efficiency
require("prototypes.paranoidal.quality")
require("prototypes.paranoidal.technology")
require("prototypes.paranoidal.verify")
