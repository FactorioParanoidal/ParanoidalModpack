if not angelsmods.refining then return end
local api = angelsmods.functions
local OV = api.OV
-- Bob's current technology owns both barrel processing and the Angel pump.
if data.raw.technology["bob-fluid-barrel-processing"] then
  OV.add_prereq("bob-fluid-barrel-processing", "angels-fluid-control")
elseif data.raw.technology["bob-fluid-barreling"] then
  OV.add_prereq("bob-fluid-barreling", "angels-fluid-control")
end
OV.converter_fluid("heavy-oil", "angels-liquid-naphtha")
OV.converter_fluid("light-oil", "angels-liquid-fuel-oil")
OV.converter_fluid("petroleum-gas", "angels-gas-methane")
if bobmods and bobmods.plates then
  local aliases = { ["nitric-acid"] = "liquid-nitric-acid", ["liquid-air"] = "gas-compressed-air",
    ["ferric-chloride-solution"] = "liquid-ferric-chloride-solution" }
  for _, name in ipairs({"chlorine", "oxygen", "hydrogen", "hydrogen-chloride", "nitrogen", "sulfur-dioxide", "nitric-acid",
      "nitrogen-dioxide", "liquid-air", "ferric-chloride-solution", "hydrogen-sulfide"}) do
    OV.converter_fluid("bob-" .. name, "angels-" .. (aliases[name] or "gas-" .. name))
  end
end

api.make_void_batch("chemical", {
  "angels-gas-compressed-air", "angels-gas-hydrogen", "angels-gas-oxygen", "angels-gas-carbon-monoxide",
  "angels-gas-carbon-dioxide", "angels-gas-hydrogen-fluoride", "angels-liquid-hydrofluoric-acid",
})
api.make_void("angels-liquid-aqueous-sodium-hydroxide", "water")
api.make_void_batch("chemical", {
  "angels-gas-chlorine", "angels-gas-hydrogen-chloride", "angels-liquid-hydrochloric-acid", "angels-gas-allylchlorid",
  "angels-gas-epichlorohydrin", "angels-gas-chlor-methane", "angels-liquid-perchloric-acid",
  "angels-liquid-ferric-chloride-solution", "angels-liquid-cupric-chloride-solution",
  "angels-gas-nitrogen", "angels-gas-ammonia", "angels-gas-nitrogen-dioxide", "angels-gas-dinitrogen-tetroxide",
  "angels-gas-nitrogen-monoxide", "angels-gas-ammonium-chloride", "angels-gas-urea", "angels-gas-melamine",
  "angels-liquid-nitric-acid", "angels-gas-monochloramine", "angels-gas-hydrazine",
  "angels-gas-methylamine", "angels-gas-dimethylamine", "angels-gas-dimethylhydrazine",
  "angels-gas-natural-1", "angels-liquid-multi-phase-oil", "crude-oil", "angels-gas-raw-1",
  "angels-liquid-condensates", "angels-liquid-ngl", "angels-gas-residual",
  "angels-gas-methane", "angels-gas-ethane", "angels-gas-butane", "angels-gas-propene",
  "angels-liquid-naphtha", "angels-liquid-mineral-oil", "angels-liquid-fuel-oil", "angels-gas-methanol",
  "angels-gas-ethylene", "angels-gas-benzene", "angels-gas-synthesis", "angels-gas-butadiene",
  "angels-liquid-phenol", "angels-liquid-ethylbenzene", "angels-liquid-styrene", "angels-gas-formaldehyde",
  "angels-liquid-polyethylene", "angels-liquid-glycerol", "lubricant", "angels-gas-acetone",
  "angels-liquid-toluene", "angels-liquid-bisphenol-a", "angels-gas-acid", "angels-gas-hydrogen-sulfide",
  "angels-gas-sulfur-dioxide", "sulfuric-acid",
})
