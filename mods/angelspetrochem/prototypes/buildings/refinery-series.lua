local series = require("__angelsrefining__/prototypes/buildings/machine-series")
local pipes = require("__angelsrefininggraphics__/pipe-pictures")
local root = "__angelspetrochemgraphics__/graphics/entity/"
local directions = {"north", "east", "south", "west"}

-- The two models have different sheet layouts. The visible shadow patches
-- are not a map of the fluid boxes, especially on the advanced refinery.
local function patch_row(xs, y)
  local layers = {}
  for i, x in ipairs(xs) do layers[i] = pipes.shadow(pipes.gas_shadow, {x, y}, 36) end
  return {layers = layers}
end

local function layer(spec, stem, part, shape, column)
  local sprite = {
    filename = stem .. part .. ".png", priority = spec.priority, frame_count = spec.frame_count,
    width = shape.width, height = shape.height, shift = util.by_pixel(shape.x, shape.y), scale = 0.5,
  }
  if shape.vertical then
    sprite.y = column and column * shape.height
  else
    sprite.x = column and column * shape.width
  end
  return sprite
end

local function graphics(spec)
  local stem = root .. spec.model .. "/" .. spec.model .. "-"
  local animation, lights = {}, {fadeout = true}
  local fire = {
    fadeout = true, constant_speed = true,
    animation = {
      filename = root .. "oil-refinery-fire-2.0/oil-refinery-fire.png", line_length = 10,
      width = 40, height = 81, frame_count = 60, animation_speed = 0.75, draw_as_glow = true, scale = 0.5,
    },
  }
  for i, dir in ipairs(directions) do
    local column = i > 1 and i - 1 or nil
    local base = layer(spec, stem, "base", spec.body, column)
    local shadow = layer(spec, stem, "shadow", spec.shadow, column)
    shadow.draw_as_shadow = true
    animation[dir] = {layers = {base, shadow}}
    fire[dir .. "_position"] = util.by_pixel(spec.fire[i][1], spec.fire[i][2])
    local light = layer(spec, stem, "light", spec.body, column)
    light.blend_mode, light.draw_as_glow = "additive-soft", true
    lights[dir .. "_animation"] = light
  end
  return {
    animation = animation,
    working_visualisations = {fire, lights, {
      always_draw = true, north_animation = patch_row(spec.north, -spec.edge),
      south_animation = patch_row(spec.south, spec.edge),
    }},
  }
end

local function ports(spec)
  local boxes = {}
  for _, x in ipairs(spec.inputs) do boxes[#boxes + 1] = series.port("input", 50, x, spec.edge) end
  for _, x in ipairs(spec.outputs) do boxes[#boxes + 1] = series.port("output", 100, x, -spec.edge) end
  return boxes
end

return function(spec)
  series.register({
    name = "angels-" .. spec.id, size = 2 * spec.edge + 1, extension = spec.extension,
    connectors = spec.connectors, tint = angelsmods.petrochem.number_tint,
    icon = "__angelspetrochemgraphics__/graphics/icons/" .. spec.id .. ".png",
    subgroup = "angels-petrochem-buildings-gas-refinery", category = spec.category,
    sound = "__angelspetrochemgraphics__/sound/gas-refinery.ogg", volume = 0.5,
    graphics = function() return graphics(spec) end, ports = function() return ports(spec) end,
    tiers = spec.tiers,
  })
end
