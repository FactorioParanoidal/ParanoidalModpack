local make_lab = require("prototypes.entity.lab")
local base = data.raw.lab.lab
base.fast_replaceable_group = "lab"
base.next_upgrade = "bob-lab-2"
make_lab{
  name = "bob-lab-2", sprite = "lab2", mining_time = 0.2, health = 250, speed = 2, slots = 4,
  inputs = {"automation-science-pack", "logistic-science-pack", "military-science-pack",
    "chemical-science-pack", "production-science-pack", "utility-science-pack", "space-science-pack"},
}

if not settings.startup["bobmods-burnerphase"].value then return end
local function surface_conditions()
  if feature_flags.space_travel then return {{property = "pressure", min = 10}} end
end

local burner_lab = make_lab{
  name = "bob-burner-lab", sprite = "lab-red", mining_time = 0.1, health = 100, speed = 0.75,
  inputs = {}, next_upgrade = "lab",
  burner = {
    type = "burner", fuel_categories = {"chemical"}, effectivity = 1, fuel_inventory_size = 1,
    emissions_per_minute = {pollution = 10}, smoke = {{name = "smoke", deviation = {0.1, 0.1}, frequency = 3}},
  },
}
if feature_flags.space_travel then burner_lab.surface_conditions = surface_conditions() end

-- Bob Power may already own the generator.
if data.raw["burner-generator"] and data.raw["burner-generator"]["bob-burner-generator"] then return end
local function generator_body()
  return {
    filename = "__bobtech__/graphics/entity/burner-generator/burner-generator.png", priority = "extra-high",
    width = 180, height = 190, frame_count = 1, repeat_count = 12, shift = util.by_pixel(40, 12),
  }
end

data:extend({{
  type = "burner-generator", name = "bob-burner-generator",
  icon = "__bobtech__/graphics/icons/burner-generator.png", icon_size = 64,
  flags = {"placeable-neutral", "player-creation"},
  minable = {mining_time = 0.5, result = "bob-burner-generator"}, max_health = 200,
  corpse = "big-remnants", dying_explosion = "medium-explosion", max_power_output = "400kW",
  resistances = {{type = "fire", percent = 70}, {type = "impact", percent = 30}},
  fast_replaceable_group = "burner-generator", collision_box = {{-1.35, -1.35}, {1.35, 1.35}},
  selection_box = {{-1.5, -1.5}, {1.5, 1.5}}, drawing_box_vertical_extension = 0.8,
  energy_source = {type = "electric", usage_priority = "secondary-output"},
  burner = {
    type = "burner", fuel_categories = {"chemical"}, effectivity = 0.75, fuel_inventory_size = 1,
    emissions_per_minute = {pollution = 15}, smoke = {{name = "smoke", position = util.by_pixel(0, -50),
      frequency = 15, starting_vertical_speed = 0, starting_frame_deviation = 60}},
  },
  idle_animation = generator_body(),
  animation = {layers = {generator_body(), {
    filename = "__bobtech__/graphics/entity/burner-generator/burner-generator-fire.png",
    priority = "high", width = 36, height = 19, frame_count = 12, shift = util.by_pixel(2, 37.5),
  }}},
  impact_category = "metal-large",
  working_sound = {sound = {filename = "__base__/sound/steam-engine-90bpm.ogg", volume = 0.6}, match_speed_to_activity = true},
  perceived_performance = {minimum = 0.25, performance_to_activity_rate = 2},
  surface_conditions = surface_conditions(),
}})
