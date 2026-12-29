-- The pack splits copied machines and previews later, after its own edits.
if mods["zzzparanoidal"] then return end
local sheets = require("__angelsrefininggraphics__/machine-sheets")
sheets.split_copies(data.raw, {
  ["__paranoidal-clowns__/graphics/entity/sluicer.png"] = {160, 160, 30, 6, 39, 67, 50, 35},
})
