local bio = require("prototypes.buildings.bio-machines")
local arboretum = bio.socket("angels-bio-arboretum-1", 8, -66.125, -11.5)
local generator = bio.socket("angels-bio-generator", 4, -4.625, 24.375)
local batch = {}

local function graphics(tree)
  local stem = tree and "trees/bio-generator-" or "trees/bio-arboretum-"
  local function layer(part)
    if tree then return bio.sheet(stem .. part, 160, 160, 1) end
    return bio.sheet(stem .. part, 224, 256, 1, nil, -0.5)
  end
  local layers = {layer("shadow"), layer("base"), layer("pipes")}
  local view = {light = {color = {r = 0.5, g = 1, b = 0.5}}}
  if tree then
    layers[4], layers[5] = layer(tree), layer("top")
    view.animation = layer("top-on")
    view.animation.priority = "high"
    view.light.intensity, view.light.size = 4, 4
  else
    layers[4] = layer("off")
    view.animation = layer("on")
    view.animation.blend_mode = "additive"
    view.apply_recipe_tint = "primary"
    view.light.intensity, view.light.size = 1, 8
  end
  return {animation = {layers = layers}, working_visualisations = {view}}
end

for i, region in ipairs({"temperate", "swamp", "desert"}) do
  bio.assembler(batch, {
    name = "angels-bio-generator-" .. region .. "-1", group = "angels-bio-generator",
    icon = "bio-" .. region .. "-generator", layered_icon = true, subgroup = "nauvis-a",
    order = "b[generator]-" .. string.char(96 + i), categories = {"angels-tree-" .. region, "angels-tree"},
    size = 3, extension = 1, speed = 0.5, energy = "100kW", pollution = -75,
    socket = generator, graphics = graphics(i),
    ports = {bio.port("input", 1000, 0, -1), bio.port("input", 1000, 0, 1)},
  })
end
bio.assembler(batch, {
  name = "angels-bio-arboretum-1", group = "angels-bio-arboretum",
  icon = "bio-arboretum", layered_icon = true, subgroup = "nauvis-a", order = "c[arboretum]-a",
  categories = {"angels-arboretum"}, size = 5, extension = 1.5, speed = 0.5, energy = "100kW", pollution = -100,
  socket = arboretum, graphics = graphics(),
  ports = {bio.port("input", 1000, 0, -2), bio.port("input", 1000, 0, 2)},
})

data:extend(batch)
-- Only the arboretum gets the productivity exception, not the three generators.
angelsmods.functions.allow_bio_productivity("angels-bio-arboretum-1")
