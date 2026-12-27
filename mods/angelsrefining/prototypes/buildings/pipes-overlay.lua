local pipes = require("__angelsrefininggraphics__/pipe-pictures")
local root = "__angelsrefininggraphics__/graphics/entity/"
local leaching = root .. "ore-leaching-plant/pipe-"
local filtration = root .. "filtration-unit/pipe-"

-- Electrowinning also uses the flotation cell's pipe set.
function angelsmods.refining.floatationpipepictures()
  return pipes.flotation()
end

-- The pack ships this sprite in Petrochem. Keep Refining's own address
-- for standalone distributions without that optional graphics package.
local leaching_south = mods["angelspetrochemgraphics"]
  and "__angelspetrochemgraphics__/graphics/entity/electrolyser/pipe-south.png"
  or leaching .. "south.png"

local function leaching_pictures(mirror)
  return {
    north = mirror and pipes.sprite(leaching .. "north2.png", 64, 64, {0, 1}, 0.5) or pipes.blank(),
    east = pipes.sprite(leaching .. (mirror and "east2.png" or "east1.png"), 64, 64, {-1, 0}, 0.5),
    south = pipes.sprite(leaching_south, 41, 40, {0.05, -0.375}),
    west = mirror and pipes.sprite(leaching .. "west2.png", 64, 64, {1, 0}, 0.5) or pipes.blank(),
  }
end

function angelsmods.refining.leachingpipepictures1()
  return leaching_pictures(false)
end
function angelsmods.refining.leachingpipepictures2()
  return leaching_pictures(true)
end

local function filtration_pictures(north)
  return {
    north = north,
    east = pipes.sprite(filtration .. "east.png", 34, 47, {-0.7, -0.1}),
    south = pipes.filtration_south(),
    west = pipes.sprite(filtration .. "west.png", 34, 47, {0.7, -0.1}),
  }
end

function angelsmods.refining.filtrationpipepictures1()
  return filtration_pictures(pipes.sprite(filtration .. "north1.png", 68, 74, {0, 1}, 0.5))
end
function angelsmods.refining.filtrationpipepictures2()
  return filtration_pictures(pipes.sprite(filtration .. "north2.png", 128, 128, {0, 1.5}, 0.5))
end

local function salination_pictures(east)
  return {north = pipes.blank(0.5), east = east, south = pipes.blank(0.5), west = pipes.blank(0.5)}
end

function angelsmods.refining.salinationplantpipepictures1()
  return salination_pictures(pipes.blank(0.5))
end
function angelsmods.refining.salinationplantpipepictures2()
  return salination_pictures(pipes.sprite(root .. "salination-plant/pipe-east2.png", 128, 128, {-1, 0}, 0.5))
end
