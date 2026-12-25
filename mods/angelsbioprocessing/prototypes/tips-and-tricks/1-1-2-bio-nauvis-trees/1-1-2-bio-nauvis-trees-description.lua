local tnt = angelsmods.functions.TNT
local description = { "", { "tips-and-tricks-description.angels-nauvis-trees" } }
for _, climate in ipairs({ "desert", "temperate", "swamp" }) do
  description[#description + 1] = tnt.get_item_from_name("angels-" .. climate .. "-tree")
  description[#description + 1] = { "tips-and-tricks-sub.angels-trees-" .. climate }
end
description[#description + 1] = { "tips-and-tricks-description.angels-nauvis-notes-trees" }
return description
