local base_name = "electric-mining-drill"
data.raw.item[base_name].order = "a[items]-b-0[electric-mining-drill]"
local folder = "__bobmining__/graphics/entity/electric-mining-drill/"
local bodies = { "east", "north", "west" }
local facings = { "east", "south", "west" }
local directions = { "north", "east", "south", "west" }
local vanilla = data.raw["mining-drill"][base_name]

-- The output is in front on the south view, behind the cover on the others.
-- Select the actual fascia by filename: other mods may insert lights, bases or masks.
local function fascia(set, direction, wet)
  if not set.working_visualisations then return end
  local suffix = "electric-mining-drill-" .. direction:sub(1, 1):upper() .. (wet and "-wet" or "") .. "-front.png"
  local field = direction .. "_animation"
  for _, visual in ipairs(set.working_visualisations) do
    local animation = visual[field]
    if animation and animation.layers then
      for _, sprite in ipairs(animation.layers) do
        if sprite.filename and sprite.filename:sub(-#suffix) == suffix then return animation.layers, sprite end
      end
    elseif animation and animation.filename and animation.filename:sub(-#suffix) == suffix then
      -- Only the matching single sprite needs a layer container.
      local layers = { animation }
      visual[field] = { layers = layers }
      return layers, animation
    end
  end
end

local first_tint = { r = 1, g = 0.7, b = 0.1, a = 1 }
local area_masks = {}
local function mask(sprite, suffix)
  local result = util.copy(sprite)
  result.filename = folder .. "electric-mining-drill-" .. suffix .. "-mask.png"
  result.tint = first_tint
  area_masks[result.filename] = folder .. "large-mining-drill-" .. suffix .. "-mask.png"
  return result
end

local function install_masks(set, wet, reference)
  if not set then return end
  for _, direction in ipairs(bodies) do
    local view = set.animation and set.animation[direction]
    local layers = view and view.layers
    if layers and layers[1] and layers[1].filename then
      table.insert(layers, 2, mask(layers[1], direction .. (wet and "-wet" or "")))
    end
  end
  for _, direction in ipairs(facings) do
    local layers, frame = fascia(set, direction, wet)
    if frame then
      if not wet then reference[direction] = frame end
      local dry = reference[direction]
      if dry then
        -- Both sets share the dry mask geometry; keep the wet frame's timing.
        local overlay = mask(frame, direction .. "-front")
        overlay.width, overlay.height, overlay.shift = dry.width, dry.height, util.copy(dry.shift)
        layers[#layers + 1] = overlay
      end
    end
  end
end
local reference = {}
install_masks(vanilla.graphics_set, false, reference)
install_masks(vanilla.wet_mining_graphics_set, true, reference)

-- Only walk actual animation nodes. Do not descend into frame_sequences, sounds,
-- connectors or other unrelated payloads of each copied prototype.
local function style(animation, speed, inputs)
  if not animation then return end
  if animation.animation_speed then animation.animation_speed = speed end
  local large = area_masks[animation.filename]
  if large then
    animation.tint = inputs.tint
    if inputs.large_area then animation.filename = large end
  end
  if animation.layers then
    for _, child in ipairs(animation.layers) do style(child, speed, inputs) end
  end
end

local function duration(dry, wet, field, frames, speed)
  local adjust_dry, adjust_wet = dry and dry[field], wet and wet[field]
  if not (adjust_dry or adjust_wet) then return end
  local value = frames / speed
  if adjust_dry then dry[field] = value end
  if adjust_wet then wet[field] = value end
end

local function style_set(set, speed, inputs)
  if not set then return end
  local animation = set.animation
  if animation and animation.north then
    for _, direction in ipairs(directions) do style(animation[direction], speed, inputs) end
  else
    style(animation, speed, inputs)
  end
  if not set.working_visualisations then return end
  for _, visual in ipairs(set.working_visualisations) do
    style(visual.animation, speed, inputs)
    style(visual.north_animation, speed, inputs)
    style(visual.east_animation, speed, inputs)
    style(visual.south_animation, speed, inputs)
    style(visual.west_animation, speed, inputs)
  end
end

function bobmods.mining.electric_mining_drill(inputs)
  local drill = util.copy(data.raw["mining-drill"][base_name])
  drill.name = inputs.name
  if drill.minable.results then
    for _, product in ipairs(drill.minable.results) do
      if product.type ~= "fluid" and product.name == base_name then product.name = inputs.name end
    end
  else
    drill.minable.result = inputs.name
  end
  if inputs.icon then drill.icon, drill.icons, drill.icon_size = inputs.icon, nil, inputs.icon_size or 64 end
  drill.max_health = inputs.max_health or 300
  drill.energy_usage = inputs.energy_usage or "100kW"
  drill.mining_speed = inputs.mining_speed or 0.5
  drill.module_slots = inputs.module_slots or 3
  drill.resource_searching_radius = inputs.resource_searching_radius or 2.49
  drill.circuit_wire_max_distance = inputs.circuit_wire_max_distance or default_circuit_wire_max_distance
  drill.next_upgrade = inputs.next_upgrade
  drill.energy_source.emissions_per_minute = inputs.emissions_per_minute or { pollution = 10 }
  local layout = { inventory_index = defines.inventory.mining_drill_modules, shift = { 0, 0.7 } }
  if drill.module_slots == 5 or drill.module_slots == 6 then layout.max_icons_per_row = 3 end
  if drill.module_slots > 4 then layout.multi_row_initial_height_modifier = -0.3 end
  drill.icons_positioning = { layout }
  local speed = (inputs.animation_speed or 1) * 0.8
  if speed <= 0 then speed = 0.8 end
  local dry, wet = drill.graphics_set, drill.wet_mining_graphics_set
  duration(dry, wet, "shift_animation_waypoint_stop_duration", 195, speed)
  duration(dry, wet, "shift_animation_transition_duration", 30, speed)
  style_set(dry, speed, inputs)
  style_set(wet, speed, inputs)
  if mods["Krastorio2"] then drill.fast_replaceable_group = base_name end
  return drill
end
