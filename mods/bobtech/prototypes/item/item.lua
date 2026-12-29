local make = require("prototypes.item.constructors")
local transport = make.science_tool("bob-advanced-logistic-science-pack",
  "__bobtech__/graphics/icons/logistic-science-pack.png", "e[advanced-logistic-science-pack]", true)
transport.localised_description = {"item-description.science-pack"}
transport.color_hint = {text = "T"}

data.raw.item.lab.weight = 100000
data:extend({
  transport,
  {
    type = "research-with-science-pack-achievement", name = "bob-research-with-transport",
    icon = "__bobtech__/graphics/icons/research-with-transport.png", icon_size = 128,
    order = "e[research]-a[research-with]-e[transport]", science_pack = transport.name,
  },
  make.lab("bob-lab-2", "lab2", "z[lab]-2"),
})

if settings.startup["bobmods-burnerphase"].value == true then
  data:extend({make.lab("bob-burner-lab", "lab-red", "z")})
  if not data.raw.item["bob-burner-generator"] then
    data:extend({{
      type = "item", name = "bob-burner-generator", icon = "__bobtech__/graphics/icons/burner-generator.png",
      icon_size = 64, subgroup = "energy", order = "bob-burner-generator", place_result = "bob-burner-generator",
      stack_size = 10, weight = 100000,
      drop_sound = {filename = "__base__/sound/item/mechanical-inventory-move.ogg", volume = 0.7},
      inventory_move_sound = {filename = "__base__/sound/item/mechanical-inventory-move.ogg", volume = 0.7},
      pick_sound = {filename = "__base__/sound/item/mechanical-inventory-pickup.ogg", volume = 0.8},
    }})
  end
end
