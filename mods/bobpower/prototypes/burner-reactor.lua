if not settings.startup["bobmods-power-heatsources"].value then return end
local pipes = require("prototypes.heat-series")
local fuel_ports = require("prototypes.fuel-ports")
local pipe_picture = require("__base__.prototypes.entity.assembler-pictures").assembler2pipepictures
local dir = "__bobpower__/graphics/burner-reactor/"
local icon = "__bobpower__/graphics/icons/burner-reactor.png"
local directions = defines.direction
local connector = circuit_connector_definitions.create_single(universal_connector_template,
  {variation = 26, main_offset = util.by_pixel(10, -20), shadow_offset = util.by_pixel(32, 0), show_shadow = false})
circuit_connector_definitions["bob-burner-reactor"] = connector

-- Neighbours connect at edge centres in the 3x3 footprint. Heat pipes use
-- two directional connections per edge, with both axes at each corner.
local function neighbours()
  local function port(x, y, facing)
    return {location = {position = {x, y}, direction = facing},
      category = "bob-heat-source", neighbour_category = {"bob-heat-source"}}
  end
  return {connections = {port(0, -1.5, directions.north), port(1.5, 0, directions.east),
    port(0, 1.5, directions.south), port(-1.5, 0, directions.west)}}
end
local function buffer(tier)
  local function port(x, y, facing) return {position = {x, y}, direction = facing} end
  return {
    max_temperature = pipes[tier].max, specific_heat = "1.5MJ", max_transfer = tier == 1 and "10GW" or "30GW",
    connections = {
      port(-1, -1, directions.north), port(1, -1, directions.north),
      port(1, -1, directions.east), port(1, 1, directions.east),
      port(1, 1, directions.south), port(-1, 1, directions.south),
      port(-1, 1, directions.west), port(-1, -1, directions.west),
    },
  }
end
local function source(spec)
  local result = {
    effectivity = spec.efficiency, emissions_per_minute = {pollution = spec.pollution},
    smoke = {{name = "smoke", frequency = spec.fluid and 20 or 30, position = {0, -1.2},
      starting_vertical_speed = 0.08, starting_frame_deviation = 60}},
  }
  if spec.fluid then
    result.type, result.burns_fluid, result.scale_fluid_usage = "fluid", true, true
    result.fluid_box = {volume = 200, pipe_connections = fuel_ports(), production_type = "input-output",
      pipe_covers = pipecoverspictures(), pipe_picture = table.deepcopy(pipe_picture)}
  else
    result.type, result.fuel_categories, result.fuel_inventory_size = "burner", {"chemical"}, 1
  end
  return result
end
local function patches(suffix, y)
  return {sheet = {filename = dir .. "reactor-connect-patches" .. suffix .. ".png",
    width = 64, height = 64, variation_count = 12, scale = 0.5, y = y}}
end
local function fire(fluid)
  local function layer(suffix, width, height, scale, x)
    return {filename = dir .. "reactor-fire" .. suffix .. ".png", priority = "high", width = width,
      height = height, frame_count = 12, scale = scale, shift = {x * 1.5, 0.671875 * 1.5}}
  end
  if not fluid then return layer("", 36, 19, 1.5, -0.03125) end
  return {layers = {layer("-fluid-1", 22, 38, 2 / 3, -0.40625), layer("-fluid-2", 17, 38, 2 / 3, 0.40625)}}
end
local function id(fluid, tier)
  local name = fluid and "bob-fluid-reactor" or "bob-burner-reactor"
  return tier == 1 and name or name .. "-" .. tier
end
local function entity(spec, name)
  local tier, fluid = spec.tier, spec.fluid
  local suffix = tier == 1 and "" or "-2"
  return {
    type = "reactor", name = name, icon = icon,
    localised_description = {"entity-description." .. id(fluid, 1), tostring(pipes[tier].max)},
    flags = {"placeable-neutral", "player-creation"}, minable = {mining_time = 0.3, result = name},
    max_health = tier == 1 and 300 or 500, corpse = "medium-remnants", impact_category = "metal-large",
    resistances = {{type = "fire", percent = 90}}, collision_box = {{-1.2, -1.2}, {1.2, 1.2}},
    selection_box = {{-1.5, -1.5}, {1.5, 1.5}}, fast_replaceable_group = "bob-burner-reactor",
    next_upgrade = tier == 1 and id(fluid, 2) or nil,
    consumption = spec.power, scale_energy_usage = false, energy_source = source(spec),
    neighbour_bonus = fluid and 0.1 or 0.25, neighbour_connectable = neighbours(), heat_buffer = buffer(tier),
    picture = {filename = dir .. "reactor.png", priority = "high", width = 84, height = 66,
      scale = 1.5, shift = {0.4375 * 1.5, 0.03125 * 1.5}},
    working_light_picture = fire(fluid), use_fuel_glow_color = true,
    light = {intensity = 0.3, size = 3, shift = {0, 0}, color = {r = 1, g = 0.9, b = 0.7}},
    lower_layer_picture = {filename = dir .. "reactor-pipes" .. suffix .. ".png", width = 192,
      height = 192, scale = 0.5, shift = {-0.03125, -0.1875}},
    connection_patches_connected = patches(suffix), connection_patches_disconnected = patches(suffix, 64),
    circuit_wire_max_distance = assembling_machine_circuit_wire_max_distance, circuit_connector = table.deepcopy(connector),
    surface_conditions = feature_flags.space_travel and {{property = "pressure", min = 10}} or nil,
  }
end
local function sound(action, volume)
  return {filename = "__base__/sound/item/metal-large-inventory-" .. action .. ".ogg", volume = volume}
end
local function item(spec, name)
  local order = spec.fluid and "b[fluid-reactor-" or "a[burner-reactor-"
  return {
    type = "item", name = name, icon = icon, subgroup = "energy", place_result = name, stack_size = 10,
    weight = 50000, order = "f[heat-energy]-" .. order .. spec.tier .. "]",
    drop_sound = sound("move", 0.7), inventory_move_sound = sound("move", 0.7), pick_sound = sound("pickup", 0.8),
  }
end
local function part(name, amount) return {type = "item", name = name, amount = amount or 1} end
local function recipe(spec, name)
  local inputs
  if spec.tier == 2 then
    inputs = {part(id(spec.fluid, 1)), part(pipes[2].name, 8), part("steel-plate", 6), part("concrete", 10)}
  elseif spec.fluid then
    inputs = {part(id(false, 1))}
  else
    inputs = {part("steel-furnace"), part(pipes[1].name, 8), part("steel-plate", 6)}
  end
  if spec.fluid then inputs[#inputs + 1] = part("pipe", 5) end
  return {type = "recipe", name = name, enabled = false, energy_required = spec.tier + 1,
    ingredients = inputs, results = {part(name)}}
end
local list = {}
local function add(value) list[#list + 1] = value end
for _, spec in ipairs({
  {tier = 1, power = "0.6MW", efficiency = 0.6, pollution = 15},
  {tier = 2, power = "1.4MW", efficiency = 0.7, pollution = 20},
  {tier = 1, power = "0.8MW", efficiency = 0.8, pollution = 15, fluid = true},
  {tier = 2, power = "1.8MW", efficiency = 0.9, pollution = 25, fluid = true},
}) do
  local name = id(spec.fluid, spec.tier)
  add(item(spec, name))
  add(recipe(spec, name))
  add(entity(spec, name))
end
for tier, count in ipairs({150, 250}) do
  local inputs = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}}
  if tier == 2 then inputs[3] = {"chemical-science-pack", 1} end
  add({
    type = "technology", name = "bob-burner-reactor-" .. tier,
    icon = "__bobpower__/graphics/icons/technology/heat-power.png", icon_size = 128,
    prerequisites = tier == 1 and {"advanced-material-processing", "bob-heat-pipe-1"}
      or {"bob-burner-reactor-1", "bob-heat-pipe-2", "concrete"},
    effects = {{type = "unlock-recipe", recipe = id(false, tier)}, {type = "unlock-recipe", recipe = id(true, tier)}},
    unit = {count = count, time = 30, ingredients = inputs}, order = "[burner-reactor]-" .. tier,
  })
end
data:extend(list)
