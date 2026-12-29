-- Standalone: both thermal drills use the same animation sheet.
local sheets = require("__angelsrefininggraphics__/machine-sheets")
local split = sheets.walker(sheets.thermal, true)
split(data.raw["mining-drill"])
split(data.raw.sprite)
