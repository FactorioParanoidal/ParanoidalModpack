-- In the pack this pass is deferred until IC has copied the original leaves.
local sheets = require("__angelsrefininggraphics__/machine-sheets")
local split = sheets.walker(sheets.refining)
split(data.raw.furnace["angels-clarifier"])
for _, machine in pairs(data.raw["assembling-machine"]) do split(machine) end
