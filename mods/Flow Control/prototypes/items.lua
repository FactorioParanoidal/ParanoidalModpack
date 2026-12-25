local item_sounds = require("__base__.prototypes.item_sounds")

local pipe_subgroup = "energy-pipe-distribution"

if settings.startup["flow-control-new-group"].value then
  pipe_subgroup = "pipe-distribution"
  if not data.raw["item-subgroup"][pipe_subgroup] then
    data:extend({{type = "item-subgroup", name = pipe_subgroup, group = "logistics", order = "da"}})
  end
  for _, name in ipairs{"pipe", "pipe-to-ground", "pump"} do
    local item = data.raw.item[name]
    if item then item.subgroup = pipe_subgroup end
  end
end

data:extend({
  {
    type = "item",
    name = "pipe-junction",
    icon = "__Flow Control__/graphics/icon/pipe-junction.png",
    icon_size = 64,
    subgroup = pipe_subgroup,
    order = "b[pipe]-a[pipe]c",
    inventory_move_sound = item_sounds.metal_small_inventory_move,
    pick_sound = item_sounds.metal_small_inventory_pickup,
    drop_sound = item_sounds.metal_small_inventory_move,
    place_result = "pipe-junction",
    stack_size = 50,
    weight = 5 * kg
  },
  {
    type = "item",
    name = "pipe-elbow",
    icon = "__Flow Control__/graphics/icon/pipe-elbow.png",
    icon_size = 64,
    subgroup = pipe_subgroup,
    order = "b[pipe]-a[pipe]d",
    inventory_move_sound = item_sounds.metal_small_inventory_move,
    pick_sound = item_sounds.metal_small_inventory_pickup,
    drop_sound = item_sounds.metal_small_inventory_move,
    place_result = "pipe-elbow",
    stack_size = 50,
    weight = 5 * kg
  },
  {
    type = "item",
    name = "pipe-straight",
    icon = "__Flow Control__/graphics/icon/pipe-straight.png",
    icon_size = 64,
    subgroup = pipe_subgroup,
    order = "b[pipe]-a[pipe]e",
    inventory_move_sound = item_sounds.metal_small_inventory_move,
    pick_sound = item_sounds.metal_small_inventory_pickup,
    drop_sound = item_sounds.metal_small_inventory_move,
    place_result = "pipe-straight",
    stack_size = 50,
    weight = 5 * kg
  },
})