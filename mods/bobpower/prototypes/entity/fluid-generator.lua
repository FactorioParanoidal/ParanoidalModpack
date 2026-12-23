local series = require("prototypes.fluid-series")
if #series == 0 then return end
local power = bobmods.power

-- Keep the public graphics factories for add-ons. The static layers and the
-- eight fan frames all occupy the same 120-frame animation period.
function power.fluid_generator_structure()
  local directory = "__bobpower__/graphics/fluid-generator/fluid-generator"
  local function layer(suffix, width, height, x, y, frames)
    frames = frames or 1
    return {
      filename = directory .. suffix .. ".png", priority = "extra-high", width = width, height = height,
      frame_count = frames, repeat_count = 120 / frames, shift = util.by_pixel(x, y), scale = 0.5,
    }
  end
  local shadow = layer("-shadow", 311, 194, 20, 0)
  shadow.draw_as_shadow = true
  return {layers = {
    {filename = directory .. "-fan-spin.png", priority = "extra-high", width = 1, height = 1, frame_count = 120},
    layer("", 264, 284, 0, 5.25), layer("-fan", 78, 70, 1, -13.5), layer("-fan-spin", 60, 46, 0, -26, 8), shadow,
  }}
end

function power.fluid_generator_pictures()
  local pictures = {}
  for _, direction in ipairs({"north", "east", "south", "west"}) do
    pictures[direction] = {animation = power.fluid_generator_structure()}
  end
  return pictures
end

local function smoke(spec, index, x, y)
  return {
    name = spec.filter and "light-smoke" or "smoke", frequency = spec.exhaust[index],
    position = util.by_pixel(x, y), north_position = util.by_pixel(x, y), east_position = util.by_pixel(x, y),
    starting_vertical_speed = 0, starting_frame_deviation = 60,
  }
end
local fuel_ports = require("prototypes.fuel-ports")
local generators = {}
for tier, spec in ipairs(series) do
  local upgrade = series[spec.next_tier]
  generators[tier] = {
    type = "generator", name = spec.name, icon = "__bobpower__/graphics/icons/fluid-generator.png",
    flags = {"placeable-neutral", "player-creation"}, minable = {mining_time = 1, result = spec.name},
    max_health = spec.health, corpse = "big-remnants", dying_explosion = "medium-explosion",
    effectivity = spec.efficiency, fluid_usage_per_tick = spec.usage, maximum_temperature = 165,
    burns_fluid = true, scale_fluid_usage = spec.power and true or nil, max_power_output = spec.power,
    resistances = {{type = "fire", percent = 70}, {type = "impact", percent = 30}},
    fast_replaceable_group = "bob-fluid-generator", next_upgrade = upgrade and upgrade.name,
    collision_box = {{-1.35, -1.35}, {1.35, 1.35}}, selection_box = {{-1.5, -1.5}, {1.5, 1.5}},
    fluid_box = {
      volume = 200, pipe_covers = pipecoverspictures(), production_type = "input-output", filter = spec.filter,
      pipe_connections = fuel_ports(),
    },
    energy_source = {type = "electric", usage_priority = "secondary-output", emissions_per_minute = {pollution = spec.pollution}},
    pictures = power.fluid_generator_pictures(), smoke = {smoke(spec, 1, 38.5, -16), smoke(spec, 2, -38, -63.5)},
    impact_category = "metal-large",
    working_sound = {sound = {filename = "__base__/sound/steam-engine-90bpm.ogg", volume = 0.6}, match_speed_to_activity = true},
    surface_conditions = feature_flags.space_travel and {{property = "pressure", min = 10}} or nil,
  }
end
data:extend(generators)
