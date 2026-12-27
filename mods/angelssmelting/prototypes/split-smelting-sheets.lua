-- Include copies in dependent mixers and leaves reintroduced by Reskins.
local sheets = require("__angelsrefininggraphics__/machine-sheets")
local split = sheets.walker(sheets.smelting)
for _, machine in pairs(data.raw["assembling-machine"]) do
  split(machine.graphics_set)
  split(machine.graphics_set_flipped)
end
