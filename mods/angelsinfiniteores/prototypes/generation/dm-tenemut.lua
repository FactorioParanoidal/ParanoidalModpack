if angelsmods.refining and not angelsmods.ores.disable_ore_override then return end
local deposits = require("prototypes.generation.ore-pairs")
deposits.external({"tenemut", "dmr18-tenemut"}, function()
  -- The glow variation is not the sheet number for these two ores.
  return {
    sheet = 7, var = 2, mining_time = 3,
    map_color = {r = 0.55, g = 0.392, b = 0.55}, tint = {r = 0.55, g = 0.392, b = 0.55},
  }
end)
