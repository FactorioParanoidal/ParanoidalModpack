local series = require("__angelsrefining__/prototypes/buildings/machine-series")
local pipes = require("__angelsrefininggraphics__/pipe-pictures")
local stem = "__angelsrefininggraphics__/graphics/entity/ore-floatation-cell/ore-flotation-cell-"

local function ports()
  return {
    series.port("input", 1000, 0, 2, pipes.flotation()),
    series.port("output", 100, 0, -2, pipes.flotation()),
  }
end

local function motion(part, count)
  return {
    filename = stem .. "animation-" .. part .. ".png", priority = "extra-high",
    width = 166, height = 117, frame_count = count, line_length = 8,
    shift = util.by_pixel_hr(62, 5), scale = 0.5,
  }
end

local function body(part, horizontal)
  return {
    filename = stem .. part .. ".png", priority = "extra-high", width = 333, height = 363,
    x = horizontal and 333 or nil, shift = util.by_pixel_hr(-1, -1), scale = 0.5,
  }
end

local function graphics()
  local animation = {}
  local covers = {always_draw = true, render_layer = "higher-object-under"}
  for _, dir in ipairs({"north", "east", "south", "west"}) do
    local horizontal = dir == "east" or dir == "west"
    animation[dir] = {layers = {
      body("base", horizontal),
      {
        filename = stem .. "shadow.png", priority = "extra-high", width = 390, height = 326,
        x = horizontal and 390 or nil, shift = util.by_pixel_hr(29, 18), draw_as_shadow = true, scale = 0.5,
      },
    }}
    covers[dir .. "_animation"] = body("pipe-cover-overlays", horizontal)
  end
  return {
    animation = animation,
    working_visualisations = {
      {always_draw = true, animation = motion("idle", 32)},
      {fadeout = true, animation = motion("base", 64)},
      {fadeout = true, apply_recipe_tint = "primary", animation = motion("water-tintable", 64)},
      {fadeout = true, apply_recipe_tint = "secondary", animation = motion("froth-tintable", 64)},
      covers,
      {
        always_draw = true,
        north_animation = pipes.shadow(pipes.refining_shadow, {0, -2}, 36),
        south_animation = pipes.shadow(pipes.refining_shadow, {0, -2}, 36),
      },
    },
  }
end

series.register({
  name = "angels-ore-floatation-cell", size = 5, connectors = {{27, -25.375, 10.875}},
  icon = "__angelsrefininggraphics__/graphics/icons/ore-floatation-cell.png", tint = angelsmods.refining.number_tint,
  subgroup = "angels-ore-floatation", category = "angels-ore-refining-t2",
  sound = "__angelsrefininggraphics__/sound/ore-floatation-cell.ogg", volume = 1,
  graphics = graphics, ports = ports, effects = {"consumption", "speed", "pollution", "productivity"},
  tiers = {
    {order = "a[ore-floatation-cell]", slots = 1, speed = 0.75, energy = "200kW", pollution = 1.2},
    {order = "b[ore-floatation-cell-2]", slots = 2, speed = 1, energy = "250kW", pollution = 1.8},
    {order = "c[ore-floatation-cell-3]", slots = 3, speed = 1.5, energy = "300kW", pollution = 2.4},
  },
})
