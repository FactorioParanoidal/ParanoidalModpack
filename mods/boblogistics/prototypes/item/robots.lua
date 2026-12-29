local R = require("prototypes.robot-series")
local move = { filename = "__base__/sound/item/robotic-inventory-move.ogg", volume = 0.8 }
local pick = { filename = "__base__/sound/item/robotic-inventory-pickup.ogg", volume = 0.5 }
local robots = {}
for _, kind in ipairs(R.kinds) do
  local prefix = kind == "logistic" and "a[robot]-a[" or "a[robot]-b["
  for tier = 1, 5 do
    local name = R.robot(kind, tier)
    local product
    if tier == 1 then
      product = data.raw.item[name]
    else
      product = {
        type = "item", name = name, place_result = name, stack_size = 50,
        drop_sound = move, inventory_move_sound = move, pick_sound = pick,
      }
      robots[#robots + 1] = product
    end
    product.order = prefix .. kind .. "-robot-" .. tier .. "]"
    product.subgroup = "bob-" .. kind .. "-robots"
    product.icon, product.icon_size = R.icon(kind, tier), 32
    product.weight = tier == 5 and 40000 or 20000
  end
end
data:extend(robots)
