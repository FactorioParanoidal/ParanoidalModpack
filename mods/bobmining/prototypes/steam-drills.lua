data.raw.item["burner-mining-drill"].weight = 10000
if not settings.startup["bobmods-mining-steamminingdrills"].value then return end
local series = require("prototypes.series")
local base_pictures = require("__base__.prototypes.entity.assembler-pictures")
local name = "bob-steam-mining-drill"
local item = series.item(name, "__base__/graphics/icons/burner-mining-drill.png", 64, "a[items]-a[steam-mining-drill]")
item.weight = 10000
local recipe = series.recipe(name, 1, { series.ingredient("burner-mining-drill", 1), series.ingredient("pipe", 2) })
local drill = table.deepcopy(data.raw["mining-drill"]["burner-mining-drill"])
drill.name, drill.icon, drill.icons, drill.icon_size = name, item.icon, nil, item.icon_size
drill.placeable_by, drill.next_upgrade = nil, nil
drill.minable = { mining_time = 0.3, result = name }
drill.max_health, drill.energy_usage, drill.mining_speed = 200, "600kW", 2
drill.resource_searching_radius = 1.99
drill.radius_visualisation_picture = {
  filename = "__base__/graphics/entity/electric-mining-drill/electric-mining-drill-radius-visualization.png", width = 10, height = 10,
}
drill.energy_source = {
  type = "fluid", effectivity = 1, emissions_per_minute = { pollution = 25 },
  fluid_box = {
    volume = 200, production_type = "input-output", filter = "steam",
    pipe_connections = {
      { flow_direction = "input-output", position = { 0.5, 0.5 }, direction = defines.direction.east },
      { flow_direction = "input-output", position = { -0.5, 0.5 }, direction = defines.direction.west },
    },
    pipe_covers = pipecoverspictures(), pipe_picture = util.copy(base_pictures.assembler2pipepictures),
  },
  burns_fluid = false, scale_fluid_usage = false, fluid_usage_per_tick = 4 / 60, maximum_temperature = 765,
  smoke = { { name = "light-smoke", frequency = 10 / 32, starting_vertical_speed = 0.08, starting_frame_deviation = 60 } },
}
local function animate(view)
  if not view then return end
  if view.layers then
    for _, layer in ipairs(view.layers) do animate(layer) end
  elseif view.filename or view.filenames or view.stripes then
    view.animation_speed = 4
  end
end
for _, field in ipairs({"graphics_set", "graphics_set_flipped"}) do
  local set = drill[field]
  local animation = set and set.animation
  if animation and animation.north then
    for _, facing in ipairs({"north", "east", "south", "west"}) do animate(animation[facing]) end
  else animate(animation) end
end
if feature_flags["space_travel"] then drill.surface_conditions = {} end
data:extend({ item, recipe, drill })
bobmods.lib.tech.add_recipe_unlock("steam-power", name)
