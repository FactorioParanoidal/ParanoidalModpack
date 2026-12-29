if not angelsmods.refining then return end
local deposits = require("prototypes.generation.ore-pairs")
-- Ore index fixes the product, resource index and mining liquid. Do not
-- renumber the surviving patches when special vanilla omits ores 5 and 6.
local grades = {
  {sheet = 6, color = {0.26, 0.30, 0.39}, time = 1, acid = "sulfuric-acid"},
  {sheet = 4, color = {0.55, 0.51, 0.49}, time = 2, acid = "angels-liquid-hydrofluoric-acid"},
  {sheet = 1, color = {0.42, 0.71, 0.86}, time = 1.5, acid = "sulfuric-acid"},
  {sheet = 3, color = {0.75, 0.75, 0.75}, time = 2.5, acid = "angels-liquid-hydrochloric-acid"},
  {sheet = 7, color = {0.68, 0.18, 0.16}, time = 2.5, acid = "angels-liquid-nitric-acid"},
  {sheet = 8, color = {0.75, 0.5, 0.25}, time = 2.5, acid = "sulfuric-acid"},
}
local function color(rgb) return {r = rgb[1], g = rgb[2], b = rgb[3]} end
for index, spec in ipairs(grades) do
  local parent = "angels-ore" .. index
  deposits.make({
    get = parent, output_name = parent, sheet = spec.sheet,
    map_color = color(spec.color), tint = color(spec.color), mining_time = spec.time, acid_to_mine = spec.acid,
  }, 5, 20 + index)
end
