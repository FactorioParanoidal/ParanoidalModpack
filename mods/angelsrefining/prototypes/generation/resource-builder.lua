-- Refining owns the shared queue when both Angel mods are present.
local autoplace = require("resource-autoplace")
local install = require("__angelsrefininggraphics__/resource-builder")
install(angelsmods.functions, autoplace, false)
