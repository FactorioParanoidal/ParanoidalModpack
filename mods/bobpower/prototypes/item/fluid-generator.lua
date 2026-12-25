local series = require("prototypes.fluid-series")
local function sound(id)
  return {filename = "__base__/sound/item/mechanical-inventory-" .. id .. ".ogg", volume = 0.8}
end
local items = {}
for tier, spec in ipairs(series) do
  items[tier] = {
    type = "item", name = spec.name, place_result = spec.name,
    icon = "__bobpower__/graphics/icons/fluid-generator.png", subgroup = "bob-energy-fluid-generator",
    order = "bob-fluid-generator-" .. tier, stack_size = 10, weight = 100000,
    drop_sound = sound("move"), inventory_move_sound = sound("move"), pick_sound = sound("pickup"),
  }
end
if #items > 0 then data:extend(items) end
