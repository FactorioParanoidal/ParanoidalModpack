if not angelsmods.bioprocessing then return end

-- Only these families move. For instance the temperate farm stays in the
-- first row, and the fish refugium does not follow the biter and puffer.
local bio = require("prototypes.bio-families")
local groups = {}
local function row(suffix, ...)
  local subgroup = "angels-bio-processing-buildings-" .. suffix
  for i = 1, select("#", ...) do
    local family = select(i, ...)
    for _, name in ipairs(family) do groups[name] = subgroup end
  end
end
row("nauvis-b", bio.temperate_generator, bio.swamp_generator, bio.desert_generator)
row("vegetabilis-b", bio.desert, bio.swamp)
row("vegetabilis-c", bio.seed, bio.composter)
row("vegetabilis-d", bio.press, bio.nutrient)
row("vegetabilis-e", bio.processor)
row("alien-b", bio.biter, bio.puffer)
extangels.sort_buildings(groups)
