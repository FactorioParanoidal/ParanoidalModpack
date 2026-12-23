-- The boss prototypes already own copies by the time Bob registers its damage type.
if not data.raw["damage-type"]["bob-pierce"] then return end
local add_pierce = require("prototypes.values")
for _, family in ipairs({"bm-motherbiterzilla", "biterzilla2", "biterzilla3"}) do
    for level = 1, 5 do
        local unit = data.raw.unit[family .. level]
        if unit and unit.resistances then add_pierce(unit.resistances) end
    end
end
local volcano = data.raw["unit-spawner"]["bm-volcano"]
if volcano and volcano.resistances then add_pierce(volcano.resistances, true) end
