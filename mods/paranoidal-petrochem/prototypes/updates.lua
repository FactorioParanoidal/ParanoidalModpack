local AF = angelsmods.functions
local OV = AF.OV
local recipes = data.raw.recipe

-- The oxidant changes, not the carrier return or any other recipe metadata.
recipes["angels-liquid-phenol"].ingredients = {
  {type = "fluid", name = "angels-gas-benzene", amount = 100},
  {type = "fluid", name = "gas-nitrous-oxide", amount = 100},
  {type = "item", name = "angels-catalyst-metal-yellow", amount = 1},
}
OV.remove_unlock("angels-advanced-chemistry-4", "angels-liquid-phenol")
for _, recipe in ipairs({
  "angels-liquid-phenol", "acetone-cyanohydrin-synthesis", "methyl-methacrylate-synthesis",
  "catalyst-metal-cyan", "nitrous-oxide-synthesis-1", "nitrous-oxide-synthesis-2",
  "sodium-nitrate-synthesis", "acrylonitrile-synthesis",
}) do
  OV.add_unlock("angels-advanced-chemistry-5", recipe)
end
OV.add_unlock("angels-nitrogen-processing-2", "hydrogen-cyanide-synthesis")
OV.add_unlock("angels-chlorine-processing-1", "phosgene-synthesis")
OV.add_unlock("angels-advanced-chemistry-3", "vinyl-chloride-synthesis")
OV.add_unlock("angels-chlorine-processing-3", "gas-phosgene")
OV.add_unlock("angels-resin-3", "PF-resin")
OV.add_prereq("angels-nitrogen-processing-2", "angels-gas-processing")
OV.add_prereq("angels-advanced-chemistry-2", "angels-chlorine-processing-2")
OV.add_prereq("plastic-pmma", "angels-advanced-chemistry-5")
OV.add_prereq("rubber-processing", "angels-ore-processing-2")

for tier, power in ipairs({"1500kW", "2000kW", "2500kW", "3000kW"}) do
  local name = tier == 1 and "angels-electrolyser" or ("angels-electrolyser-" .. tier)
  local machine = data.raw["assembling-machine"][name]
  if machine then machine.energy_usage = power end
end
recipes["angels-gas-compressed-air"].energy_required = 1
recipes["angels-air-separation"].energy_required = 1
for _, polymer in ipairs({"abs", "pvc", "pmma", "pc"}) do
  AF.allow_productivity("liquid-plastic-" .. polymer)
end

-- Bob ores can have individual resources disabled. Choose a complete pair
-- before replacing the ingredients; the alias alone does not guarantee an item.
local items = data.raw.item
local function ore(name)
  local resolved = AF.get_ore_name(name)
  if items[resolved] then return resolved end
  if items[name] then return name end
end
local first, second
if items["bob-zinc-ore"] and items["bob-gold-ore"] then
  first, second = "bob-zinc-ore", "bob-gold-ore"
else
  first, second = ore("angels-zinc-ore"), ore("angels-bauxite-ore")
  if not (first and second) then first, second = "angels-ore1", "angels-ore4" end
end
recipes["catalyst-metal-cyan"].ingredients = {
  {type = "item", name = "angels-catalyst-metal-carrier", amount = 10, ignored_by_stats = 10},
  {type = "item", name = first, amount = 1},
  {type = "item", name = second, amount = 1},
}
