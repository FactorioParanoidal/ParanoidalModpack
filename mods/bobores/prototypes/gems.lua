local gems = require("prototypes.gem-catalog")
local function sound(action, volume)
  return {filename = "__base__/sound/item/resource-inventory-" .. action .. ".ogg", volume = volume}
end
local function ore(id, icon, order, stack_size, weight)
  return {
    type = "item", name = id, icon = "__bobores__/graphics/icons/" .. icon .. ".png", icon_size = 32,
    subgroup = "bob-gems-ore", order = order, stack_size = stack_size, weight = weight,
    drop_sound = sound("move", 0.8), inventory_move_sound = sound("move", 0.8), pick_sound = sound("pickup", 0.6),
  }
end
if bobmods.ores.settings.UnsortedGemOre then
  local input = ore("bob-gem-ore", "gem-ore", "a-0[bob-gem-ore]", 200, 5000)
  data:extend({input, {
    type = "recipe", name = "bob-sort-gem-ore", energy_required = 1,
    ingredients = {{type = "item", name = input.name, amount = 1}}, results = gems.products(gems.sorting),
    subgroup = input.subgroup, icon = input.icon, icon_size = input.icon_size, order = "a-0",
    allow_productivity = true, hide_from_signal_gui = false,
  }})
end
local items = {}
for i, gem in ipairs(gems.sorting) do
  items[i] = ore(gems.id(gem), gem .. "-ore", string.char(96 + i) .. "-1", 100, 2500)
end
data:extend(items)
