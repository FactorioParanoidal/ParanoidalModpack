-- Дополнительные жидкости для слива через отстойник.
local fluids = {
  "angels-liquid-coolant-used", "liquid-phosphoric-acid", "liquid-mercury", "angels-liquid-pulping-liquor",
  "angels-liquid-brown-liquor", "angels-liquid-black-liquor", "angels-liquid-white-liquor",
  "angels-liquid-cellulose-acetate-mixture", "angels-liquid-fermentation-raw", "angels-liquid-nutrient-pulp",
  "liquid-lactic-acid", "angels-liquid-acetic-acid", "angels-liquid-propionic-acid", "angels-liquid-hydrochloric-acid",
  "angels-liquid-acetic-anhydride", "angels-liquid-raw-vegetable-oil", "angels-liquid-vegetable-oil", "thorium-solution",
  "angels-alien-goo",
}
for ore = 8, 9 do
  for _, suffix in ipairs({"sludge", "anode-sludge", "solution", "slime"}) do
    fluids[#fluids + 1] = "angels-ore" .. ore .. "-" .. suffix
  end
end
for _, name in ipairs({
  "angels-liquid-cupric-chloride-solution", "angels-liquid-ferric-chloride-solution", "bob-ammoniated-brine", "bob-brine",
  "gas-hydrogen-peroxide", "bob-heavy-water", "bob-pure-water", "bi-biomass", "bob-tungstic-acid",
  "angels-liquid-fish-atmosphere", "angels-liquid-polluted-fish-atmosphere", "crystal-matrix", "sulfuric-acid",
  "angels-liquid-hexachloroplatinic-acid", "angels-liquid-titanium-tetrachloride", "angels-liquid-trichlorosilane",
  "angels-liquid-tungstic-acid", "angels-liquid-raw-fish-oil", "angels-liquid-fish-oil", "bob-liquid-fuel",
  "angels-liquid-mineral-oil", "lubricant", "angels-liquid-hexafluorosilicic-acid", "angels-liquid-hydrofluoric-acid",
  "bob-alien-acid", "bob-alien-explosive", "bob-alien-poison", "bob-alien-fire", "perchloric-acid",
  "angels-liquid-water-semiheavy-1", "angels-liquid-water-semiheavy-2", "angels-liquid-water-semiheavy-3",
  "angels-liquid-water-heavy", "liquid-tetraethyllead", "bob-sulfuric-nitric-acid",
}) do fluids[#fluids + 1] = name end
angelsmods.functions.make_void_batch("water", fluids)
