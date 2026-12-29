local processing = require("prototypes.gem-processing")
local gem_drop_move = { filename = "__base__/sound/item/resource-inventory-move.ogg", volume = 0.8 }
local gem_pick = { filename = "__base__/sound/item/resource-inventory-pickup.ogg", volume = 0.6 }
local subgroups = { [3] = "bob-gems-raw", [4] = "bob-gems-cut", [5] = "bob-gems-polished" }

data:extend(processing.series(function(name, grade, gem, index)
  return {
    type = "item", name = name,
    icon = "__bobplates__/graphics/icons/gems/" .. gem .. "-" .. grade .. ".png",
    icon_size = 32,
    subgroup = subgroups[grade],
    order = string.char(96 + index) .. "-" .. grade,
    stack_size = 100,
    drop_sound = gem_drop_move,
    inventory_move_sound = gem_drop_move,
    pick_sound = gem_pick,
    weight = grade == 3 and 625 or 500,
  }
end))
