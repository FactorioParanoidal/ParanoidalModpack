local pipes = require("__angelsrefininggraphics__/pipe-pictures")
local root = "__angelspetrochemgraphics__/graphics/entity/"

function angelsmods.petrochem.electrolyserpictures()
  return {
    north = pipes.blank(nil, {-0.08, 0.45}), east = pipes.blank(),
    south = pipes.sprite(root .. "electrolyser/pipe-south.png", 41, 40, {5 / 32, -8 / 32}),
    west = pipes.blank(nil, {0.62, 0.05}),
  }
end

local function north_only(north)
  return {north = north or pipes.blank(), east = pipes.blank(), south = pipes.blank(), west = pipes.blank()}
end

function angelsmods.petrochem.separatorpipepictures1()
  return north_only(pipes.sprite(root .. "separator/pipe-north2.png", 96, 96, util.by_pixel(4, 36), 0.5))
end
function angelsmods.petrochem.separatorpipepictures2()
  return north_only(pipes.sprite(root .. "separator/pipe-north1.png", 96, 96, util.by_pixel(3, 36), 0.5))
end
function angelsmods.petrochem.separatorpipepictures2mirror()
  return north_only()
end
function angelsmods.petrochem.steamcrackerpipepictures1()
  return north_only(pipes.sprite(root .. "steam-cracker/pipe-north1.png", 64, 64, {0, 1}, 0.5))
end
function angelsmods.petrochem.steamcrackerpipepictures1mirror()
  return north_only()
end
