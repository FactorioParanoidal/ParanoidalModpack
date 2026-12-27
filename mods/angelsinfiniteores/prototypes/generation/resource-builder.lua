local autoplace = require("resource-autoplace")
-- Never replace Refining's builder. Standalone retains its full stages
-- objects for custom sheets and its own maximum/subgroup conventions.
if not angelsmods.functions.make_resource then
  local install = require("__angelsrefininggraphics__/resource-builder")
  install(angelsmods.functions, autoplace, true)
end
