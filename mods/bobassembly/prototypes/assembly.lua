local series = require("prototypes.assembler-series")
local item = series.item
if not data.raw["recipe-category"]["basic-crafting"] then
  data:extend({{ type = "recipe-category", name = "basic-crafting" }})
end
data:extend({{ type = "item-subgroup", name = "bob-assembly-machine", group = "production", order = "e-b" }})

-- Match the existing animation, not Bob's own fixed 32-frame sheets. In 2.1
-- the first animated layer can follow a static layer or use repeat_count.
local function reskin(tier, tint)
  local name = "assembling-machine-" .. tier
  local proto, machine = data.raw.item[name], data.raw["assembling-machine"][name]
  local icon = "__bobassembly__/graphics/icons/" .. name .. ".png"
  proto.icon, proto.icon_size, proto.weight = icon, 32, 20000
  machine.icon, machine.icon_size = icon, 32
  local layers = machine.graphics_set.animation.layers
  local frames = 1
  for _, layer in pairs(layers) do
    local count = layer.frame_count or layer.repeat_count
    if count and count > 1 then frames = count; break end
  end
  table.insert(layers, series.mask(tint, frames))
end

data.raw.item["assembling-machine-1"].weight = 20000
reskin(2, { r = 0.7, g = 0.7, b = 0.1 })
reskin(3, { r = 0.7, g = 0.2, b = 0.1 })

series.add({
  tier = 4, model = 2, sound = 2, tint = { r = 0.1, g = 0.5, b = 0.7 },
  health = 400, speed = 2, pollution = 1.5, power = "300kW", slots = 4,
  ingredients = {
    item("assembling-machine-3", 1), item("processing-unit", 3), item("steel-plate", 9), item("iron-gear-wheel", 5),
  },
  tech = "automation-4", parents = { "automation-3", "processing-unit", "production-science-pack" },
  count = 100, packs = 4, time = 45, order = "a-b-d",
})
series.add({
  tier = 5, model = 3, sound = 3, tint = { r = 0.7, g = 0.1, b = 0.7 },
  health = 500, speed = 2.75, pollution = 1, power = "390kW", slots = 5,
  ingredients = {
    item("bob-assembling-machine-4", 1), item("processing-unit", 3), item("steel-plate", 9), item("iron-gear-wheel", 5),
  },
  tech = "automation-5", parents = { "automation-4", "utility-science-pack" },
  count = 120, packs = 5, time = 60, order = "a-b-e",
})
series.add({
  tier = 6, model = 3, sound = 3, tint = { r = 0.1, g = 0.7, b = 0.1 },
  health = 600, speed = 3.5, pollution = 0.75, power = "480kW", slots = 6,
  ingredients = {
    item("bob-assembling-machine-5", 1), item("processing-unit", 3), item("steel-plate", 5),
    item("iron-plate", 5), item("iron-gear-wheel", 5),
  },
  tech = "automation-6", parents = { "automation-5", "space-science-pack" },
  count = 150, packs = 6, time = 75, order = "a-b-f",
})

local freeze = require("prototypes.assembler-freezing")
for tier = 4, 6 do
  freeze(data.raw["assembling-machine"]["bob-assembling-machine-" .. tier], "100kW", tier == 4 and 2 or 3, 0.5)
end
