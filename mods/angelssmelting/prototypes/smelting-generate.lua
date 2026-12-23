if not angelsmods.refining then return end
local api = angelsmods.functions
if bobmods and bobmods.plates then
  api.OV.converter_fluid("bob-tungstic-acid", "angels-liquid-tungstic-acid")
end
api.make_void_batch("chemical", {
  "angels-liquid-chlorauric-acid", "angels-liquid-hexachloroplatinic-acid", "angels-gas-silane",
  "angels-liquid-trichlorosilane", "angels-liquid-titanium-tetrachloride", "angels-gas-tungsten-hexafluoride",
  "angels-liquid-hexafluorosilicic-acid", "angels-liquid-tungstic-acid",
})
api.make_void("angels-liquid-coolant", "water")
