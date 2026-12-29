local OV = angelsmods.functions.OV

require("prototypes.bio-processing-override")
require("prototypes.bio-processing-generate")
-- Paranoidal filters out the entire Bioprocessing tutorial category.
if not mods["zzzparanoidal"] then
  require("prototypes.tips-and-tricks.tips-and-tricks")
end

OV.execute()
require("prototypes.crop-sources")
