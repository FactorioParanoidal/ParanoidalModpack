local AF = angelsmods.functions
local show_formula = settings.startup["angels-show-chemical-formula"].value
local icons = "__paranoidal-petrochem__/graphics/icons/"
local subgroup = "angels-petrochem-chlorine-fluids"
local fluids = {}

-- The molecule formula drives both colours and all subscripts in the tooltip.
-- The three colour bands are a separate Angel's icon convention, not a formula.
local function molecular(name, formula, bands, picture, heat_capacity, temperature)
  local gas = name:sub(1, 4) == "gas-"
  local make_icon = gas and AF.create_gas_fluid_icon or AF.create_liquid_fluid_icon
  local description
  if show_formula then
    local text = formula:gsub("%d+", "[font=default-tiny-bold]%0[/font]")
    description = { "tooltip-description.chemical-formula", text }
  end
  local fluid = {
    type = "fluid", name = name, subgroup = subgroup,
    icons = make_icon({icon = picture, icon_size = 72}, bands),
    localised_description = description,
    default_temperature = temperature or 25,
    gas_temperature = gas and (temperature or 25) or nil,
    max_temperature = temperature or 100,
    heat_capacity = heat_capacity or "1kJ",
    base_color = AF.fluid_color(formula), flow_color = AF.flow_color(formula),
  }
  fluids[#fluids + 1] = fluid
  return fluid
end

local function compound(name, formula, bands, file, heat_capacity)
  local picture = icons .. "raw/" .. file .. ".png"
  molecular(name, formula, bands, picture, heat_capacity).auto_barrel = true
end

compound("liquid-dichlorobutene", "C4H6Cl2", "CHCl", "dichlorobutene", "0.1kJ")
compound("liquid-chlorobutadiene", "C4H5Cl", "CHCl", "chloroprene")
compound("gas-hydrogen-cyanide", "HCN", "CHN", "hydrogen-cyanide")
compound("liquid-acetone-cyanohydrin", "C4H7NO", "CNO", "acetone-cyanohydrin")
compound("liquid-acrylonitrile", "C3H3N", "CNO", "acrylonitrile")
compound("liquid-methyl-methacrylate", "C5H8O2", "CHO", "methyl-methacrylate")
compound("gas-vinyl-chloride", "C2H3Cl", "CClH", "vinyl-chloride")
compound("gas-acetylene", "C2H2", "CHH", "acetylene")
compound("gas-vinyl-acetylene", "C4H4", "CCH", "vinyl-acetylene")
compound("gas-nitrous-oxide", "N2O", "NNO", "nitrous-oxide")
compound("liquid-lactic-acid", "C3H6O3", "COH", "lactic-acid")

for _, name in ipairs({"liquid-rubber-pre", "liquid-rubber-masterbatch"}) do
  fluids[#fluids + 1] = {
    type = "fluid", name = name, subgroup = subgroup,
    icons = {{icon = icons .. name .. ".png", icon_size = 64}},
    default_temperature = 25, max_temperature = 100, heat_capacity = "1kJ",
    base_color = {r = 1, g = 1, b = 1}, flow_color = {r = 1, g = 1, b = 1},
    auto_barrel = true,
  }
end

molecular("gas-phosgene", "COCl2", "CClO",
  "__angelspetrochemgraphics__/graphics/icons/molecules/phosgene.png", "0.1kJ", 0).order = "h"

data:extend(fluids)
