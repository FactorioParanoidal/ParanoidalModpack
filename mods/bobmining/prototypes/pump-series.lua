-- Bob's oil and water pumps share the chassis and research ladder, but not
-- the output positions, graphics or migration rules of the oil pumpjack.
local series = require("prototypes.series")
local ingredient = series.ingredient
local vanilla = data.raw["mining-drill"].pumpjack
local function recipe(name, previous, circuit, water)
  local parts = {}
  if previous then parts[1] = ingredient(previous, 1) end
  parts[#parts + 1] = ingredient(previous and "steel-plate" or "iron-plate", water and 10 or 20)
  parts[#parts + 1] = ingredient("iron-gear-wheel", 10)
  parts[#parts + 1] = ingredient(circuit, 5)
  parts[#parts + 1] = ingredient("pipe", 10)
  return series.recipe(name, water and 2 or 5, parts)
end

local function chassis(name, icon, size, tier, spec, water, upgrade)
  local radius = water and "__bobmining__/graphics/entity/water-miner/water-miner" or "__base__/graphics/entity/pumpjack/pumpjack"
  local slots = water and tier or tier + 1
  local layout = {
    inventory_index = defines.inventory.mining_drill_modules, shift = { 0, 0.5 }, multi_row_initial_height_modifier = -0.3,
  }
  if slots > 4 then layout.max_icons_per_row = 3 end
  return {
    type = "mining-drill", name = name, icon = icon, icon_size = size, flags = { "placeable-neutral", "player-creation" },
    minable = { mining_time = 1, result = name }, resource_categories = { water and "water" or "basic-fluid" },
    max_health = 50 * (tier + 1), corpse = "big-remnants", dying_explosion = "medium-explosion",
    collision_box = { { -1.2, -1.2 }, { 1.2, 1.2 } }, selection_box = { { -1.5, -1.5 }, { 1.5, 1.5 } },
    drawing_box_vertical_extension = 1,
    energy_source = { type = "electric", emissions_per_minute = { pollution = water and 1 or 10 }, usage_priority = "secondary-input" },
    output_fluid_box = { volume = 1000, pipe_covers = pipecoverspictures() },
    energy_usage = spec.energy, mining_speed = spec.speed, resource_searching_radius = 0.49, vector_to_place_result = { 0, 0 },
    module_slots = slots, icons_positioning = { layout }, fast_replaceable_group = "pumpjack",
    radius_visualisation_picture = { filename = radius .. "-radius-visualization.png", width = 12, height = 12 },
    monitor_visualization_tint = { r = 78, g = 173, b = 255 },
    working_sound = { sound = { filename = "__base__/sound/pumpjack.ogg" } },
    circuit_connector = util.copy(circuit_connector_definitions.pumpjack), circuit_wire_max_distance = 5 + tier * 2.5,
    next_upgrade = upgrade,
  }
end

local function oil_geometry(drill)
  -- Base 2.1 turned the east/west outlet and mirrors old 2.0 pumps on load.
  drill.output_fluid_box.pipe_connections = util.copy(vanilla.output_fluid_box.pipe_connections)
  drill.use_mirroring = vanilla.use_mirroring
  drill.migrate_horizontal_mirroring = vanilla.migrate_horizontal_mirroring
  drill.graphics_set = util.copy(vanilla.graphics_set)
  drill.graphics_set_flipped = util.copy(vanilla.graphics_set_flipped)
end

return function(profile)
  local water = profile.water
  local prefix = water and "bob-water-miner-" or "bob-pumpjack-"
  local tech = water and prefix or "bob-pumpjacks-"
  local icon = water and "__bobmining__/graphics/icons/waterdrill.png" or "__base__/graphics/icons/pumpjack.png"
  local size = water and 128 or 64
  local technology_icon = water and icon or "__base__/graphics/technology/oil-gathering.png"
  local order = water and "b[fluids]-c[water-miner-" or "b[fluids]-b[pumpjack-"
  local items, recipes, drills, technologies = {}, {}, {}, {}
  local previous
  if not water then previous = "pumpjack" end
  for i, spec in ipairs(profile) do
    local name = prefix .. i
    local tier = water and i or i + 1
    items[i] = series.item(name, icon, size, order .. tier .. "]", true)
    recipes[i] = recipe(name, previous, spec.circuit, water)
    local drill = chassis(name, icon, size, tier, spec, water, i < #profile and prefix .. (i + 1) or nil)
    if water then profile.geometry(drill) else oil_geometry(drill) end
    if feature_flags["freezing"] then
      drill.heating_energy = "50kW"
      if mods["space-age"] then
        drill.graphics_set.reset_animation_when_frozen = true
        if water then drill.graphics_set.frozen_patch = util.copy(vanilla.graphics_set.frozen_patch) end
      end
    end
    drills[i] = drill
    technologies[i] = series.technology(tech .. tier, name, technology_icon, water and 128 or 256,
      spec.requires, spec.count, water and tier or tier + 1)
    previous = name
  end
  series.extend(items, recipes, drills, technologies)
end
