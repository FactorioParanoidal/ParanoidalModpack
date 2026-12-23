if not angelsmods.refining then return end
local api = angelsmods.functions
local water = {
  "angels-thermal-water", "angels-mineral-sludge", "angels-slag-slurry", "angels-crystal-slurry", "angels-crystal-seedling",
  "water", "angels-water-purified", "angels-water-yellow-waste", "angels-water-saline", "angels-water-mineralized",
}
if angelsmods.petrochem then
  for _, color in ipairs({"red", "green", "greenyellow"}) do water[#water + 1] = "angels-water-" .. color .. "-waste" end
end
if angelsmods.smelting then
  for _, kind in ipairs({"viscous", "heavy", "concentrated", "light", "thin"}) do water[#water + 1] = "angels-water-" .. kind .. "-mud" end
end
api.make_void_batch("water", water)
api.OV.add_unlock("fluid-handling", "angels-barreling-pump")
for _, name in ipairs({"fill-barrel", "barrel"}) do
  local subgroup = data.raw["item-subgroup"][name]
  if subgroup then subgroup.group = "angels-fluid-control" end
end
api.move_item("barrel", "angels-fluid-control", "h")
api.move_item("barrel", "angels-fluid-control", "h", "recipe")
api.move_item("storage-tank", "angels-fluid-tanks", "b[medium-tank]-a[mk1]-a[regular]")
