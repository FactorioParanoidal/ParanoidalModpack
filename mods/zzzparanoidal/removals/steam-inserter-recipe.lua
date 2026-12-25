-- Паровой манипулятор больше не изготавливается. Предмет и существующие сущности сохраняются.
local name = "bob-steam-inserter"
require("tweaks.technology.unlock-batch").remove_where(function(recipe) return recipe == name end)
data.raw.recipe[name] = nil
