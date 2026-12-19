if not mods['space-age'] then return end
local sounds = require('__base__.prototypes.entity.sounds')
local rock_name = mf_demolisher_corpse_rock_name or 'huge-rock'

local function particle(name, count, deviation, x, y, spread, height, speed, scatter)
  return {
    type = 'create-particle', particle_name = name, repeat_count = count, repeat_count_deviation = deviation,
    affects_target = false, show_in_tooltip = false, offsets = {{x,y}},
    offset_deviation = {{-spread, -spread}, {spread, spread}},
    initial_height = height, initial_height_deviation = height / 2,
    initial_vertical_speed = speed, initial_vertical_speed_deviation = speed/2,
    speed_from_center = scatter, speed_from_center_deviation = scatter/2,
    frame_speed = 1, rotate_offsets = false
  }
end

local function blood_effects()
  local blood = particle('blood-particle', 7, 0, 0.02344, -0.6016, 0.5, 0.2, 0.062, 0.1)
  blood.initial_vertical_speed_deviation, blood.speed_from_center_deviation = 0.05, 0.047
  blood.tail_length, blood.tail_width = 25, 1
  local carpet = particle('blood-particle-carpet', 11, 0, 0, -0.3594, 1, 0.1, 0.04, 0.1)
  carpet.initial_vertical_speed_deviation, carpet.speed_from_center_deviation = 0.04, 0.041
  carpet.tail_length, carpet.tail_length_deviation, carpet.tail_width = 21, 3, 1
  local spray = particle('blood-particle-carpet', 13, 1, 0, 0, 1, 0.1, 0.018, 0.19)
  spray.initial_height_deviation, spray.initial_vertical_speed_deviation = 0.01, 0.005
  spray.speed_from_center_deviation = 0.041
  spray.tail_length, spray.tail_length_deviation, spray.tail_width = 11, 7, 1
  local fluid = particle('internal-fluids-particle', 20, 5, 0, -0.3125, 1, 0.3, 0.055, 0.042)
  fluid.initial_height_deviation, fluid.initial_vertical_speed_deviation = 0.5, 0.038
  fluid.tail_length, fluid.tail_length_deviation, fluid.tail_width = 10, 12, 1
  local small = particle('guts-entrails-particle-small-medium', 4, 2, 0, -0.3281, 0.5, 1, 0.078, 0.07)
  local big = particle('guts-entrails-particle-big', 4, 2, -0.01563, -0.3438, 0.5, 1, 0.078, 0.07)
  for _, part in ipairs({small, big}) do
    part.initial_height_deviation, part.initial_vertical_speed_deviation = 0.52, 0.05
    part.speed_from_center_deviation, part.frame_speed, part.frame_speed_deviation = 0.05, 0.5, 0.2
  end
  return {blood, carpet, spray, fluid, small, big, {type = 'play-sound', sound = table.deepcopy(sounds.spawner_gore)}}
end

local function stone(effect)
  local size = effect.particle_name and effect.particle_name:match('^vulcanus%-stone%-particle%-(.+)$')
  if not size then return end
  effect.particle_name = 'huge-rock-stone-particle-' .. size
  effect.repeat_count = math.ceil((effect.repeat_count or 1)/4)
end

function change_demo_stone(entry)
  if entry.effect.type then return stone(entry.effect) end
  for _, effect in ipairs(entry.effect) do stone(effect) end
end

-- Match the intended Vulcanus effects, not their positions in the original
-- lists. Keep collision damage, cliff destruction and other mods' effects.
local function adapt_motion(unit, base)
  local effects = unit.update_effects
  if not effects then return end
  local remove = {[base .. '-ash-cloud-trail'] = true, [base .. '-trail-upper'] = true, [base .. '-trail-lower'] = true}
  local function keep(effect)
    return not remove[effect.entity_name] and effect.smoke_name ~= 'demolisher-mining-smoke-front'
      and effect.particle_name ~= 'vulcanus-blood-particle-lower-layer-small'
  end
  local retained = {}
  for _, entry in ipairs(effects) do
    local effect = entry.effect
    if not effect.type then
      local filtered = {}
      for _, item in ipairs(effect) do
        if keep(item) then filtered[#filtered+1] = item end
      end
      entry.effect = filtered
    end
    if (effect.type and keep(effect)) or (not effect.type and #entry.effect > 0) then
      change_demo_stone(entry)
      retained[#retained+1] = entry
    end
  end
  unit.update_effects = retained
end

local function adapt_death(unit, base, head)
  local effects = unit.dying_trigger_effect
  if not effects then return end -- the tail has no separate death triggers
  local retained = {}
  for _, effect in ipairs(effects.type and {effects} or effects) do
    local name = effect.particle_name or ''
    if effect.type == 'create-entity' and effect.entity_name == base .. '-corpse' then
      effect.entity_name = rock_name
    end
    local lava = name:find('^vulcanus%-lava%-particle%-')
    local skin = name:find('^demolisher%-skin%-particle%-') and not (head and name == 'demolisher-skin-particle-big')
    if not lava and not skin and not (head and effect.smoke_name == 'demolisher-dying-smoke') then
      retained[#retained+1] = effect
    end
  end
  for _, effect in ipairs(blood_effects()) do retained[#retained+1] = effect end
  unit.dying_trigger_effect = retained
end

function create_mf_nauvis_demolisher(base)
  local head = table.deepcopy(data.raw['segmented-unit'][base])
  head.name, head.localised_name = 'mf_' .. base, {'entity-name.' .. base}
  head.healing_per_tick = 0.01
  head.factoriopedia_simulation, head.update_effects_while_enraged, head.revenge_attack_parameters = nil, nil, nil
  adapt_motion(head, base)
  adapt_death(head, base, true)
  -- Equal scales reuse a segment. Preserve each attachment but never copy
  -- the same prototype or register the same ID twice.
  local variants, batch = {}, {}
  for _, spec in ipairs(head.segment_engine.segments) do
    local name = spec.segment
    if not variants[name] then
      local segment = table.deepcopy(data.raw.segment[name])
      segment.name = 'mf_' .. name
      adapt_motion(segment, base)
      adapt_death(segment, base, false)
      variants[name] = segment.name
      batch[#batch+1] = segment
    end
    spec.segment = variants[name]
  end
  batch[#batch+1] = head
  data:extend(batch)
end

for _, size in ipairs({'small', 'medium', 'big'}) do create_mf_nauvis_demolisher(size .. '-demolisher') end
