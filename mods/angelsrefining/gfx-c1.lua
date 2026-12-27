-- Standalone mode also needs the compact idle sheet in copied machines and previews.
local sheets = require("__angelsrefininggraphics__/machine-sheets")
sheets.split_copies(data.raw, sheets.flotation)
