local series = require("__angelsrefining__/prototypes/buildings/machine-series")
local pipes = require("__angelsrefininggraphics__/pipe-pictures")
local root = "__angelsrefininggraphics__/graphics/entity/hydro-plant/"
local stem = root .. "hydro-plant-"
local directions = {"north", "east", "south", "west"}

local function pictures(variant)
  return {
    north = pipes.sprite(root .. "pipe-north" .. variant .. ".png", 48, 48, {-0.08, 0.45}),
    east = pipes.blank(),
    south = pipes.sprite(root .. "pipe-south1.png", 48, 48, {0.06, -0.6}),
    west = pipes.sprite(root .. "pipe-west" .. variant .. ".png", 48, 48, {0.62, 0.05}),
  }
end

local function ports()
  return {
    series.port("input", 1000, -2, -3, pictures(1)),
    series.port("output", 100, 2, 3, pictures(2)),
    series.port("output", 100, -2, 3, pictures(1)),
  }
end

local function rotating_parts(part, width, height, x, y)
  local layers = {}
  local visual = {always_draw = true, animation = {layers = layers}}
  for _, dir in ipairs(directions) do visual[dir .. "_position"] = util.by_pixel(x, y) end
  for i, offset in ipairs({-47.75, 0.125, 48}) do
    layers[i] = {
      filename = stem .. part .. ".png", priority = "extra-high", width = width, height = height,
      frame_count = 24, line_length = 6, animation_speed = 0.5, shift = util.by_pixel(0, offset), scale = 0.5,
    }
  end
  return visual
end

local function graphics(flipped)
  local suffix = flipped and "-flipped.png" or ".png"
  local shadows, connections = {always_draw = true}, {always_draw = true}
  for i, dir in ipairs(directions) do
    local key = dir .. "_animation"
    shadows[key] = {
      filename = stem .. "shadow" .. suffix, priority = "extra-high", draw_as_shadow = true,
      width = 538, height = 454, frame_count = 1, x = (i - 1) * 538, y = 0,
      shift = util.by_pixel(20, 10.5), scale = 0.5,
    }
    connections[key] = {
      filename = stem .. "pipe-connections" .. suffix, priority = "extra-high",
      width = 459, height = 491, frame_count = 1, x = (i - 1) * 459, y = 0, scale = 0.5,
    }
  end
  local x = flipped and 2 or -2
  return {
    animation = {layers = {{
      filename = stem .. "base.png", priority = "extra-high", width = 459, height = 491,
      shift = util.by_pixel(0, 0), scale = 0.5,
    }}},
    working_visualisations = {
      rotating_parts("fan", 107, 77, -52.5, -43),
      rotating_parts("dynamo", 40, 36, 14.5, -21.5),
      shadows, connections,
      {
        always_draw = true,
        north_animation = pipes.shadow(pipes.refining_shadow, {x, -3}, 36),
        south_animation = {layers = {
          pipes.shadow(pipes.refining_shadow, {x, -3}, 36), pipes.shadow(pipes.refining_shadow, {-x, -3}, 36),
        }},
      },
    },
  }
end

series.register({
  name = "angels-hydro-plant", size = 7, connectors = {{25, 50.625, 42}},
  icon = "__angelsrefininggraphics__/graphics/icons/hydro-plant.png", tint = angelsmods.refining.number_tint,
  subgroup = "angels-water-treatment-building", category = "angels-water-treatment",
  sound = "__angelsrefininggraphics__/sound/ore-leaching-plant.ogg", volume = 0.65,
  graphics = graphics, mirror = true, ports = ports,
  -- Tiers 2 and 3 intentionally share the original sorting key.
  tiers = {
    {order = "a[hydro-plant]", slots = 1, speed = 1, energy = "150kW", pollution = 1.8},
    {order = "b[hydro-plant2-]", slots = 2, speed = 1.5, energy = "200kW", pollution = 2.4},
    {order = "b[hydro-plant2-]", slots = 2, speed = 2, energy = "250kW", pollution = 3},
  },
})
