local series = require("__angelsrefining__/prototypes/buildings/machine-series")

local function ports()
  local pipes = angelsmods.petrochem
  local input = series.port("input", 1000, 0, 2, pipes.separatorpipepictures1())
  local middle = series.port("output", 100, 0, -2, pipes.separatorpipepictures1())
  -- Only one outer socket carries the picture in each orientation.
  local blank = pipes.separatorpipepictures2mirror()
  local left = series.port("output", 100, -2, -2, pipes.separatorpipepictures2())
  left.mirrored_pipe_picture = blank
  local mirror = pipes.separatorpipepictures2()
  local right = series.port("output", 100, 2, -2)
  right.mirrored_pipe_picture = mirror
  return {input, middle, left, right}
end

series.register({
  name = "angels-separator", subgroup = "angels-petrochem-buildings-oil-refinery",
  category = "angels-petrochem-separation", size = 5, extension = 0.3,
  connectors = {{25, 30, 27.875}},
  icon = "__angelspetrochemgraphics__/graphics/icons/separator.png", icon_size = 32,
  tint = angelsmods.petrochem.number_tint, sound = "__angelspetrochemgraphics__/sound/separator.ogg", volume = 0.65,
  graphics = function()
    return {animation = {layers = {{
      filename = "__angelspetrochemgraphics__/graphics/entity/separator/separator.png",
      width = 224, height = 224, frame_count = 1, shift = {0, 0},
    }}}}
  end,
  ports = ports,
  tiers = {
    {order = "a[separator]-a", slots = 2, speed = 1, energy = "200kW", pollution = 1.2},
    -- This item alone also supplies a top-level size alongside its layers.
    {order = "a[separator]-b", item_icon_size = 32, slots = 2, speed = 1.5, energy = "250kW", pollution = 1.8},
    {order = "a[separator]-c", slots = 2, speed = 2, energy = "300kW", pollution = 2.4},
    {order = "a[separator]-d", slots = 2, speed = 2.5, energy = "325kW", pollution = 3},
  },
})
