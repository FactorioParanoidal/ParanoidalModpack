local sounds = require("__base__.prototypes.item_sounds")
local items = {}
for i, tier in ipairs(require("prototypes.tiers").early) do
  items[i] = {
    type = "item", name = tier.name, icon = tier.icon, order = tier.order,
    subgroup = "smelting-machine", place_result = tier.name, stack_size = 20, weight = 100 * kg,
    inventory_move_sound = table.deepcopy(sounds.metal_large_inventory_move),
    pick_sound = table.deepcopy(sounds.metal_large_inventory_pickup),
    drop_sound = table.deepcopy(sounds.metal_large_inventory_move),
  }
end
data:extend(items)
