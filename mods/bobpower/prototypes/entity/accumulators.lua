if not settings.startup['bobmods-power-accumulators'].value then return end
local sounds = require('__base__.prototypes.entity.sounds')
local series = require('prototypes.accumulator-series')
local power = bobmods.power

-- Keep the public picture functions used by skins. A fresh layer tree is
-- needed for each animation: only the static plate repeats for all 24 frames.
function power.large_accumulator_picture(tint, repeat_count)
  return {layers = {
    {filename = '__bobpower__/graphics/accumulator/large-accumulator.png', priority = 'high',
      width = 130, height = 221, repeat_count = repeat_count, shift = util.by_pixel(0, -19),
      tint = tint and table.deepcopy(tint), scale = 0.5},
    {filename = '__bobpower__/graphics/accumulator/large-accumulator-shadow.png', priority = 'high',
      width = 274, height = 106, repeat_count = repeat_count, shift = util.by_pixel(49, 6),
      draw_as_shadow = true, scale = 0.5},
  }}
end
local function animation(state, width, height, x)
  return {layers = {
    power.large_accumulator_picture({r = 1, g = 1, b = 1, a = 1}, 24),
    {filename = '__base__/graphics/entity/accumulator/accumulator-' .. state .. '.png', priority = 'high',
      width = width, height = height, line_length = 6, frame_count = 24, blend_mode = 'additive',
      shift = util.by_pixel(x, -38), scale = 0.5},
  }}
end
function power.large_accumulator_charge() return animation('charge', 178, 206, 0) end
function power.large_accumulator_discharge() return animation('discharge', 174, 214, -1) end

local function graphics(large, donor)
  local g = donor and table.deepcopy(donor) or {charge_cooldown = 30, discharge_cooldown = 60}
  if large then
    g.picture = power.large_accumulator_picture()
    g.charge_animation = power.large_accumulator_charge()
    g.discharge_animation = power.large_accumulator_discharge()
  else
    g.picture = accumulator_picture()
    g.charge_animation = accumulator_charge()
    g.discharge_animation = accumulator_discharge()
  end
  g.charge_light = {intensity = 0.3, size = 7, color = {r = 1, g = 1, b = 1}}
  g.discharge_light = {intensity = 0.7, size = 7, color = {r = 1, g = 1, b = 1}}
  return g
end

local function sound(id, volume)
  return {filename = '__base__/sound/accumulator-' .. id .. '.ogg', volume = volume}
end
local function active_sound(id, offset, inverted)
  local clip = sound(id, 0.4)
  clip.modifiers = {type = 'main-menu', volume_multiplier = 1.44}
  return {sound = clip, activity_to_volume_modifiers = {inverted = inverted, offset = offset},
    fade_in_ticks = 4, fade_out_ticks = 20, match_volume_to_activity = true}
end
local function working_sound(dual)
  local result = {idle_sound = sound('idle', 0.4), max_sounds_per_prototype = 3}
  if dual then
    result.main_sounds = {active_sound('working', 2, true), active_sound('discharging', 1)}
  else
    result.sound, result.fade_in_ticks, result.fade_out_ticks = sound('working', 1), 10, 30
  end
  return result
end

local wire = {9, 10, 12.5}
local function accumulator(name, row, tier)
  local entity
  if name == 'accumulator' then
    entity = data.raw.accumulator.accumulator
    entity.localised_name = {'entity-name.bob-large-accumulator'}
    entity.localised_description = {'entity-description.bob-large-accumulator'}
  else
    entity = {
      type = 'accumulator', name = name, icon = '__base__/graphics/icons/accumulator.png', icon_size = 64,
      flags = {'placeable-neutral', 'player-creation'}, minable = {mining_time = 0.5, result = name},
      max_health = 50 + 100 * tier, corpse = 'accumulator-remnants', dying_explosion = 'accumulator-explosion',
      collision_box = {{-0.9, -0.9}, {0.9, 0.9}}, selection_box = {{-1, -1}, {1, 1}},
      water_reflection = accumulator_reflection(), impact_category = 'metal',
      open_sound = table.deepcopy(sounds.machine_open), close_sound = table.deepcopy(sounds.machine_close),
      working_sound = working_sound(name == 'bob-fast-accumulator'),
      circuit_connector = table.deepcopy(circuit_connector_definitions.accumulator),
      circuit_wire_max_distance = wire[tier], default_output_signal = {type = 'virtual', name = 'signal-A'},
    }
  end
  entity.fast_replaceable_group = 'accumulator'
  entity.next_upgrade = tier < 3 and series.name(row, tier + 1) or nil
  entity.drawing_box_vertical_extension = row.kind == 'large' and 1 or 0.5
  entity.chargable_graphics = graphics(row.kind == 'large', entity.chargable_graphics)
  entity.energy_source = {type = 'electric', usage_priority = 'tertiary', buffer_capacity = row.capacity[tier],
    input_flow_limit = row.input[tier] .. 'kW', output_flow_limit = row.output[tier] .. 'kW'}
  return entity
end
local additions = {}
for tier = 1, 3 do
  for _, row in ipairs(series) do
    local name = series.name(row, tier)
    local entity = accumulator(name, row, tier)
    if name ~= 'accumulator' then additions[#additions + 1] = entity end
  end
end
data:extend(additions)
