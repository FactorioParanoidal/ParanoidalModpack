-- Only reviewed Paranoidal fluids: never infer ambient temperature from a prototype's
-- old value alone. Steam, coolant, isotope loops, abstract carriers and unknown mods
-- keep their own thermal behaviour.
local ambient = 15
local ambient_fluids = {
    "angels-alien-goo", "angels-alien-spores",
    "angels-crystal-seedling", "angels-crystal-slurry",
    "angels-gas-acid", "angels-gas-ammonia", "angels-gas-ammonium-chloride", "angels-gas-argon",
    "angels-gas-butadiene", "angels-gas-butane", "angels-gas-carbon-dioxide",
    "angels-gas-carbon-monoxide", "angels-gas-chlor-methane", "angels-gas-chlorine",
    "angels-gas-compressed-air", "angels-gas-deuterium", "angels-gas-dimethylamine",
    "angels-gas-ethane", "angels-gas-ethylene", "angels-gas-formaldehyde",
    "angels-gas-hydrogen", "angels-gas-hydrogen-chloride", "angels-gas-hydrogen-sulfide",
    "angels-gas-melamine", "angels-gas-methane", "angels-gas-methylamine", "angels-gas-monochloramine",
    "angels-gas-natural-1",
    "angels-gas-nitrogen", "angels-gas-nitrogen-monoxide", "angels-gas-oxygen",
    "angels-gas-propene", "angels-gas-puffer-atmosphere", "angels-gas-raw-1",
    "angels-gas-residual", "angels-gas-silane", "angels-gas-sulfur-dioxide", "angels-gas-synthesis", "angels-gas-urea",
    "angels-liquid-acetic-anhydride", "angels-liquid-aqueous-sodium-hydroxide",
    "angels-liquid-black-liquor", "angels-liquid-brown-liquor", "angels-liquid-cellulose-acetate",
    "angels-liquid-cellulose-acetate-mixture", "angels-liquid-chlorauric-acid",
    "angels-liquid-concrete", "angels-liquid-condensates", "angels-liquid-cupric-chloride-solution",
    "angels-liquid-ethylbenzene", "angels-liquid-fermentation-raw", "angels-liquid-ferric-chloride-solution",
    "angels-liquid-fish-atmosphere", "angels-liquid-fish-oil", "angels-liquid-fuel-oil",
    "angels-liquid-green-liquor", "angels-liquid-hexachloroplatinic-acid", "angels-liquid-hexafluorosilicic-acid",
    "angels-liquid-hydrochloric-acid", "angels-liquid-hydrofluoric-acid", "angels-liquid-mineral-oil",
    "angels-liquid-multi-phase-oil", "angels-liquid-naphtha", "angels-liquid-ngl", "angels-liquid-nitric-acid",
    "angels-liquid-nutrient-pulp", "angels-liquid-perchloric-acid", "angels-liquid-polluted-fish-atmosphere",
    "angels-liquid-propionic-acid", "angels-liquid-pulping-liquor", "angels-liquid-raw-fish-oil",
    "angels-liquid-raw-vegetable-oil", "angels-liquid-resin", "angels-liquid-rubber", "angels-liquid-styrene",
    "angels-liquid-titanium-tetrachloride", "angels-liquid-toluene", "angels-liquid-trichlorosilane",
    "angels-liquid-tungstic-acid", "angels-liquid-vegetable-oil", "angels-liquid-white-liquor",
    "angels-mineral-sludge", "angels-ore8-anode-sludge", "angels-ore8-slime", "angels-ore8-sludge", "angels-ore8-solution",
    "angels-ore9-anode-sludge", "angels-ore9-slime", "angels-ore9-sludge", "angels-ore9-solution", "angels-slag-slurry",
    "angels-water-concentrated-mud", "angels-water-green-waste", "angels-water-greenyellow-waste",
    "angels-water-heavy-mud", "angels-water-light-mud", "angels-water-mineralized", "angels-water-purified",
    "angels-water-red-waste", "angels-water-saline", "angels-water-thin-mud", "angels-water-viscous-mud", "angels-water-yellow-waste",
    "bi-biomass", "bob-alien-acid", "bob-alien-explosive", "bob-alien-fire", "bob-alien-poison", "bob-liquid-fuel", "bob-nitroglycerin",
    "clowns-gas-fluorine", "clowns-liquid-dimethylmercury", "clowns-liquid-mercury", "clowns-liquid-phosphoric-acid", "clowns-water-radioactive-waste",
    "crude-oil", "diesel-fuel", "fluid-tetraethyllead", "lubricant", "sulfuric-acid", "water",
    "gas-acetylene", "gas-chloroethane", "gas-nitrous-oxide", "gas-phosgene", "gas-vinyl-acetylene", "gas-vinyl-chloride",
    "liquid-acetone-cyanohydrin", "liquid-acrylonitrile", "liquid-chlorobutadiene", "liquid-dichlorobutene",
    "liquid-lactic-acid", "liquid-methyl-methacrylate", "liquid-rubber-masterbatch", "liquid-rubber-pre",
    "y-con_water", "y-liquid-uc2", "y_emulsion", "y_hydrogen", "y_richemulsion", "y_syngas_raw", "ye_cornoil", "ye_slurry",
}

-- Liquids below would freeze as pure substances at 15 C. The vapours are explicitly
-- gases in the build (including its gas reservoir); retain that role, not just the ID.
local phase_temperatures = {
    {"angels-liquid-acetic-acid", 25},
    {"angels-liquid-bisphenol-a", 170},
    {"angels-liquid-glycerol", 25},
    {"angels-liquid-phenol", 50},
    {"angels-gas-acetone", 60, 56},
    {"angels-gas-allylchlorid", 50, 45},
    {"angels-gas-benzene", 85, 80},
    {"angels-gas-dimethylhydrazine", 90, 85},
    {"angels-gas-dinitrogen-tetroxide", 25, 21},
    {"angels-gas-epichlorohydrin", 125, 117},
    {"angels-gas-ethanol", 85, 78},
    {"angels-gas-hydrazine", 120, 114},
    {"angels-gas-hydrogen-fluoride", 25, 20},
    {"angels-gas-methanol", 70, 65},
    {"angels-gas-nitrogen-dioxide", 25, 21},
    {"angels-gas-tungsten-hexafluoride", 25, 18},
    {"gas-hydrogen-cyanide", 30, 26},
}

local fluids = data.raw.fluid
local function set_default(name, temperature, gas_threshold)
    local fluid = fluids[name]
    if not fluid then return end -- Optional mod integrations may not supply this fluid.
    local old = fluid.default_temperature
    if old ~= 0 and old ~= 15 and old ~= 20 and old ~= 25 then return end

    local max = fluid.max_temperature
    if max and (max == old or max < temperature) then
        fluid.max_temperature = temperature
    end
    if gas_threshold then
        fluid.gas_temperature = gas_threshold
    elseif fluid.gas_temperature == old then
        -- Keep the old comparison with the default, rather than turning a liquid into a gas.
        fluid.gas_temperature = temperature
    end
    fluid.default_temperature = temperature
end

for _, name in ipairs(ambient_fluids) do set_default(name, ambient) end
for _, row in ipairs(phase_temperatures) do set_default(row[1], row[2], row[3]) end

-- KS Power's refinery used a fixed 25 C, while its generated barrel recipe uses the
-- prototype default. Leave one temperature source; do not touch explicit thermal processes.
local diesel_recipe = data.raw.recipe["diesel-fuel"]
if diesel_recipe and fluids["diesel-fuel"] and fluids["diesel-fuel"].default_temperature == ambient then
    for _, product in ipairs(diesel_recipe.results or {}) do
        if product.type == "fluid" and product.name == "diesel-fuel" and product.temperature == 25 then
            product.temperature = nil
        end
    end
end
