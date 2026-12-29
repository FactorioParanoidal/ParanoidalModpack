local bio = require("prototypes.buildings.bio-machines")
local socket = bio.socket("angels-crop-farm", 4, 38.5, 55.125)
local batch = {}

-- Keep registration order distinct from menu order. Swamp uses the water field.
local function farm(region, order, field, animation)
  local basic = region == "basic"
  local categories
  if basic then
    categories = {"angels-temperate-farming", "angels-desert-farming", "angels-swamp-farming", "angels-basic-farming"}
  else
    categories = {"angels-" .. region .. "-farming", "angels-advanced-" .. region .. "-farming"}
  end
  bio.assembler(batch, {
    name = basic and "angels-crop-farm" or "angels-" .. region .. "-farm",
    icon = region .. "-farm", subgroup = "vegetabilis-a", order = order,
    size = 5, group = "angels-crop-farm", socket = socket, categories = categories,
    speed = basic and 1 or 2, energy = basic and "100kW" or "125kW", pollution = basic and -40 or -80,
    graphics = {
      animation = {layers = {
        bio.sheet("crop-farm/farm-base", 224, 224, 1),
        bio.sheet("crop-farm/field-" .. field, 224, 224, 1),
      }},
      working_visualisations = {{
        apply_recipe_tint = "primary",
        animation = bio.sheet("crop-farm/field-animation-" .. animation, 224, 224, 6, basic and 0.005 or 0.01),
      }},
    },
    ports = {bio.port("input", 1000, 0, -2)},
  })
end
farm("basic", "a", "basic", 1)
farm("temperate", "ba", "temperate", 2)
farm("desert", "bc", "desert", 3)
farm("swamp", "bb", "water", 4)

data:extend(batch)
for i = 1, #batch, 2 do angelsmods.functions.allow_bio_productivity(batch[i].name) end
