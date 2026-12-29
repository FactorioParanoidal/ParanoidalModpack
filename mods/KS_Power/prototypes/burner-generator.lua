require "util"

local effects = require("prototypes.burner-effects")

local function animation(axis, width, height, y, shadow_x)
  local path = "__KS_Power__/graphics/entity/burner-generator/hr-burner-generator-" .. axis
  local function layer(suffix, x, shadow)
    return {
      filename = path .. suffix,
      priority = "extra-high",
      width = width,
      height = height,
      scale = 0.5,
      shift = util.by_pixel(x, y),
      frame_count = 1,
      draw_as_shadow = shadow,
    }
  end
  return {layers = {layer(".png", 0), layer("-shadow.png", shadow_x, true)}}
end

local north_animation = animation("h", 241, 160, 4, 20)
local east_animation = animation("v", 186, 224, -0.5, 12)

local north_smoke = {-0.05, 0.8}
local east_smoke = {-0.1, 0.7}
data:extend({
  {
    type = "item",
    name = "burner-generator",
    icon = "__KS_Power__/graphics/icons/burner-generator-icon.png",
    icon_size = 64,
    flags = {},
    subgroup = "energy",
    order = "b[steam-power]-c[burner-generator]",
    place_result = "burner-generator",
    stack_size = 10
  },

  {
    type = "recipe",
    name = "burner-generator",
    enabled = true,
    ingredients =
    {
      {type = "item", name = "boiler", amount = 1},
      {type = "item", name = "iron-plate", amount = 4},
      {type = "item", name = "iron-gear-wheel", amount = 5},
      {type = "item", name = "pipe", amount = 4}
    },
    results = {{type = "item", name = "burner-generator", amount = 1}}
  },
  {
    type = "burner-generator",
    name = "burner-generator",
    icon = "__KS_Power__/graphics/icons/burner-generator-icon.png",
    icon_size = 64,
    flags = {"placeable-neutral","player-creation"},
    minable = {mining_time = 1, result = "burner-generator"},
    max_health = 300,
    corpse = "small-remnants",
    effectivity = 0.25,
    resistances =
    {
      {
        type = "fire",
        percent = 70
      }
    },
    collision_box = {{-1.2, -0.8}, {1.2, 0.8}},
    selection_box = {{-1.5, -1}, {1.5, 1}},
    energy_source =
    {
      type = "electric",
      usage_priority = "secondary-output"
    },
    burner =
    {
      type = "burner",
      fuel_inventory_size = 2,
      effectivity = 0.25,
      emissions_per_minute = {pollution = 30},
      light_flicker = {color = {0,0,0}},
      smoke =
      {
        {
          name = "smoke",
          frequency = 10,
          north_position = north_smoke,
          south_position = north_smoke,
          east_position = east_smoke,
          west_position = east_smoke,
          starting_vertical_speed = 0.03,
        },
        {
          name = "burner-generator-smoke",
          frequency = 30,
          north_position = north_smoke,
          south_position = north_smoke,
          east_position = east_smoke,
          west_position = east_smoke,
          starting_vertical_speed = 0.01,
          starting_vertical_speed_deviation = 0.01,
          deviation = {0.1, 0.1}
        },
      }
    },
    animation =
    {
      north = north_animation,
      south = north_animation,
      east = east_animation,
      west = east_animation
    },
    working_sound = effects.sound(),
    perceived_performance = effects.performance(),
    max_power_output = "0.5MW",
  },

  effects.smoke("burner-generator-smoke", {
    duration = 50, fade_in = 5, fade_away = 30,
    tint = 0.5, scale = 0.20, speed = 32 / 200,
  }),
})