-- Numbered processing plants. Build a fresh item and machine together rather
-- than copying a registered prototype (which may already have been patched).
local series = {}
local standard_effects = {"consumption", "speed", "productivity", "pollution"}

-- Rows are {variation, pixel x, pixel y}. A single row applies to all four
-- directions, but the connector builder is free to mutate each input.
local function connector(rows)
  local vector = {}
  for i = 1, 4 do
    local row = rows[i] or rows[1]
    vector[i] = {
      variation = row[1], show_shadow = true,
      main_offset = util.by_pixel(row[2], row[3]), shadow_offset = util.by_pixel(row[2], row[3]),
    }
  end
  return circuit_connector_definitions.create_vector(universal_connector_template, vector)
end

-- A non-tiered family can publish a vector under its own shared key.
series.connector = connector

-- Outward north/south ports are the default. A corner port may face sideways.
function series.port(flow, volume, x, y, picture, direction)
  return {
    production_type = flow, volume = volume, pipe_picture = picture, pipe_covers = pipecoverspictures(),
    pipe_connections = {{
      flow_direction = flow, position = {x, y},
      direction = direction or (y < 0 and defines.direction.north or defines.direction.south),
    }},
  }
end

local function icons(spec, level)
  return angelsmods.functions.add_number_icon_layer({
    {icon = spec.icon, icon_size = spec.icon_size or 64, scale = spec.icon_scale},
  }, level, spec.tint)
end

function series.register(spec)
  local id = spec.name
  -- Most families publish a shared vector. A machine that only gains a
  -- circuit socket on later tiers supplies those connectors individually.
  if spec.connectors then circuit_connector_definitions[id] = connector(spec.connectors) end
  local prototypes = {}
  local edge = spec.size / 2
  local radius = edge - 0.1
  for level, tier in ipairs(spec.tiers) do
    local name = level == 1 and id or id .. "-" .. level
    local numbered = icons(spec, level)
    local socket = spec.connectors and circuit_connector_definitions[id] or tier.circuit_connector
    prototypes[#prototypes + 1] = {
      type = "item", name = name, icons = numbered, icon_size = tier.item_icon_size,
      subgroup = spec.subgroup, order = tier.order, place_result = name, stack_size = 10,
    }
    prototypes[#prototypes + 1] = {
      type = "assembling-machine", name = name, icons = table.deepcopy(numbered),
      flags = {"placeable-neutral", "player-creation"},
      collision_mask = not spec.default_mask and angelsmods.functions.set_building_collision_mask("asm", {"elevated_rail"}) or nil,
      minable = {mining_time = 1, result = name}, fast_replaceable_group = id,
      next_upgrade = spec.tiers[level + 1] and id .. "-" .. (level + 1),
      max_health = 300, corpse = "big-remnants", dying_explosion = "medium-explosion",
      collision_box = {{-radius, -radius}, {radius, radius}},
      selection_box = {{-edge, -edge}, {edge, edge}}, drawing_box_vertical_extension = spec.extension,
      module_slots = tier.slots, allowed_effects = {table.unpack(spec.effects or standard_effects)},
      crafting_categories = tier.categories or {spec.category}, crafting_speed = tier.speed,
      energy_source = tier.energy_source or {
        type = "electric", usage_priority = "secondary-input", emissions_per_minute = {pollution = tier.pollution},
      },
      energy_usage = tier.energy, circuit_connector = socket,
      circuit_wire_max_distance = socket and default_circuit_wire_max_distance,
      graphics_set = spec.graphics(false), graphics_set_flipped = spec.mirror and spec.graphics(true),
      use_mirroring = spec.mirror, fluid_boxes = spec.ports and spec.ports(),
      fluid_boxes_off_when_no_fluid_recipe = spec.fluid_boxes_off_when_no_fluid_recipe,
      impact_category = "metal",
      working_sound = {
        sound = {filename = spec.sound, volume = spec.volume, audible_distance_modifier = spec.audible_distance_modifier},
        idle_sound = {filename = "__base__/sound/idle1.ogg", volume = 0.6},
      },
    }
  end
  data:extend(prototypes)
end

return series
