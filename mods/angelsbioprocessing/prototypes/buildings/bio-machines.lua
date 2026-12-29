-- Non-tiered machines. Each caller still publishes one ordered batch; the
-- productivity exceptions are registered only after the machines exist.
local series = require("__angelsrefining__/prototypes/buildings/machine-series")
local root = "__angelsbioprocessinggraphics__/graphics/"
local bio = {port = series.port}

function bio.socket(name, variation, x, y)
  local vector = series.connector({{variation, x, y}})
  circuit_connector_definitions[name] = vector
  return vector
end

-- These sheets have a square grid of frames, not necessarily square cells.
function bio.sheet(path, width, height, columns, speed, offset)
  return {
    filename = root .. "entity/" .. path .. ".png", width = width, height = height,
    line_length = columns, frame_count = columns * columns,
    shift = {0, offset or 0}, animation_speed = speed,
  }
end

local function pair(batch, spec, kind)
  local name = spec.name
  local edge = spec.size / 2
  local radius = edge - 0.1
  local item = {
    type = "item", name = name, place_result = name, stack_size = 10,
    subgroup = "angels-bio-processing-buildings-" .. spec.subgroup, order = spec.order,
  }
  local entity = {
    type = kind, name = name, minable = {mining_time = 1, result = name},
    collision_box = {{-radius, -radius}, {radius, radius}},
    selection_box = {{-edge, -edge}, {edge, edge}}, drawing_box_vertical_extension = spec.extension,
    fast_replaceable_group = spec.group or name, module_slots = 2,
    crafting_categories = spec.categories or {name}, crafting_speed = spec.speed,
    energy_source = {
      type = "electric", usage_priority = "secondary-input", emissions_per_minute = {pollution = spec.pollution},
    },
    energy_usage = spec.energy, circuit_connector = spec.socket,
    circuit_wire_max_distance = default_circuit_wire_max_distance,
    graphics_set = spec.graphics, impact_category = "metal",
  }
  local icon = root .. "icons/" .. spec.icon .. ".png"
  if spec.layered_icon then
    item.icons = {{icon = icon, icon_size = 32}}
    entity.icons = {{icon = icon, icon_size = 32}}
  else
    item.icon, item.icon_size = icon, 32
    entity.icon, entity.icon_size = icon, 32
  end
  batch[#batch + 1] = item
  batch[#batch + 1] = entity
  return entity
end

local function machine_sounds(entity)
  entity.open_sound = {filename = "__base__/sound/machine-open.ogg", volume = 0.85}
  entity.close_sound = {filename = "__base__/sound/machine-close.ogg", volume = 0.75}
  entity.repair_sound = {filename = "__base__/sound/manual-repair-simple.ogg"}
end

function bio.assembler(batch, spec)
  local entity = pair(batch, spec, "assembling-machine")
  entity.flags = {"placeable-neutral", "player-creation"}
  entity.max_health, entity.corpse, entity.dying_explosion = 300, "big-remnants", "medium-explosion"
  entity.allowed_effects = {"consumption", "speed", "productivity", "pollution"}
  entity.collision_mask = spec.mask
  entity.fluid_boxes = spec.ports
  entity.match_animation_speed_to_activity = spec.match_activity
  if spec.machine_sounds then
    machine_sounds(entity)
  else
    entity.working_sound = {
      sound = spec.sound or {filename = "__base__/sound/chemical-plant.ogg"},
      idle_sound = {filename = "__base__/sound/idle1.ogg", volume = 0.6},
    }
  end
end

-- Single-input furnaces have their own inventory, sounds and module rules.
function bio.furnace(spec)
  local batch = {}
  spec.size, spec.speed, spec.pollution = 3, 2, 0.01 * 60
  local entity = pair(batch, spec, "furnace")
  entity.flags = {"placeable-neutral", "placeable-player", "player-creation"}
  entity.max_health, entity.corpse = 100, "small-remnants"
  entity.resistances = {{type = "fire", percent = 80}, {type = "explosion", percent = 30}}
  entity.allowed_effects = {"consumption", "speed", "pollution"}
  entity.source_inventory_size, entity.result_inventory_size = 1, spec.results
  entity.cant_insert_at_source_message_key = spec.message
  machine_sounds(entity)
  data:extend(batch)
end

return bio
