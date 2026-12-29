local deposits = require("prototypes.generation.ore-pairs")

-- Coal survives Refining's ore replacement. Each parent must be queued
-- immediately before its core, in the original patch registration order.
local function core(name, density, spec)
  spec.get, spec.output_name = name, name
  spec.acid_to_mine = name == "coal" and "water" or "sulfuric-acid"
  spec.mining_time = 1
  deposits.make(spec, density)
end

deposits.update("coal", "b-aa", true, 8, 1, 1.1)
core("coal", 5, {
  sheet = 2, map_color = {r = 0, g = 0, b = 0}, tint = {r = 0.2, g = 0.2, b = 0.2},
})
if angelsmods.refining and not angelsmods.ores.disable_ore_override then return end

deposits.update("iron-ore", "b-ab", true, 10, 1.10, 1.5)
core("iron-ore", 5, deposits.iron())

deposits.update("copper-ore", "b-ac", true, 8, 1.10, 1.2)
core("copper-ore", 4, {
  sheet = 2, map_color = {r = 0.803, g = 0.388, b = 0.215}, tint = {r = 0.8, g = 0.39, b = 0.22},
})

deposits.update("stone", "b-ad", true, 8, 1.10, 1.2)
core("stone", 4, {
  sheet = 3, map_color = {r = 0.478, g = 0.450, b = 0.317}, tint = {r = 0.48, g = 0.45, b = 0.32},
})

deposits.update("uranium-ore", "b-ae", false, 8, 1.10, 1.2)
core("uranium-ore", 4, {
  sheet = 4, map_color = {r = 0, g = 0.7, b = 0}, tint = {r = 0, g = 0.7, b = 0},
})
