local packs = require("prototypes.alien-packs")
if not packs[1] then return end

local function science_tool(name, icon, order)
  return {
    type = "tool", name = name, icon = icon, subgroup = "science-pack", order = order,
    stack_size = 200, weight = kg, durability = 1,
    durability_description_key = "description.science-pack-remaining-amount-key",
    factoriopedia_durability_description_key = "description.factoriopedia-science-pack-remaining-amount-key",
    durability_description_value = "description.science-pack-remaining-amount-value",
    drop_sound = {filename = "__base__/sound/item/science-inventory-move.ogg", volume = 0.6},
    inventory_move_sound = {filename = "__base__/sound/item/science-inventory-move.ogg", volume = 0.6},
    pick_sound = {filename = "__base__/sound/item/science-inventory-pickup.ogg", volume = 0.6},
  }
end

local items = {
  science_tool("bob-science-pack-gold", "__bobtech__/graphics/icons/science-pack-gold.png", "g[science-pack-5-a]"),
}
for _, pack in ipairs(packs) do
  items[#items + 1] = science_tool(pack.name, pack.icon, pack.order)
end
items[#items + 1] = {
  type = "item", name = "bob-lab-alien", icon = "__bobtech__/graphics/icons/lab-alien.png",
  subgroup = "production-machine", order = "z[lab]-alien", place_result = "bob-lab-alien",
  stack_size = 10, weight = 100000,
  drop_sound = {filename = "__base__/sound/item/lab-inventory-move.ogg", volume = 0.8},
  inventory_move_sound = {filename = "__base__/sound/item/lab-inventory-move.ogg", volume = 0.8},
  pick_sound = {filename = "__base__/sound/item/lab-inventory-pickup.ogg", volume = 0.6},
}
data:extend(items)
