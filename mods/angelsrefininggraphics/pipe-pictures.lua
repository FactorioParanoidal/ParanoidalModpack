-- The connection, its mirror and every direction are independently editable.
local pipes = {}
local refining = "__angelsrefininggraphics__/graphics/entity/"
local flotation = refining .. "ore-floatation-cell/pipe-"
local south = refining .. "filtration-unit/pipe-south.png"

function pipes.sprite(filename, width, height, shift, scale)
  return {
    filename = filename, priority = "extra-high", width = width, height = height,
    shift = shift, scale = scale,
  }
end

function pipes.blank(scale, shift)
  return pipes.sprite("__core__/graphics/empty.png", 1, 1, shift or {0, 0}, scale)
end

function pipes.filtration_south()
  return pipes.sprite(south, 34, 39, {0, -0.75})
end

function pipes.flotation()
  return {
    north = pipes.sprite(flotation .. "north.png", 48, 48, {0.01, 0.95}),
    east = pipes.sprite(flotation .. "east.png", 40, 45, {-0.71875, 0.1}),
    south = pipes.filtration_south(),
    west = pipes.sprite(flotation .. "west.png", 40, 45, {0.78125, 0.01}),
  }
end

-- Only Petrochem and its dependents request the second shadow variant.
pipes.refining_shadow = refining .. "clarifier/vertical-pipe-shadow-patch.png"
pipes.gas_shadow = "__angelspetrochemgraphics__/graphics/entity/gas-refinery/vertical-pipe-shadow-patch.png"

function pipes.shadow(filename, shift, repeats)
  return {
    filename = filename, priority = "high", width = 128, height = 128,
    repeat_count = repeats, draw_as_shadow = true, shift = shift, scale = 0.5,
  }
end

return pipes
