local sheets = require("particle-animations")
local sounds = require("__base__/prototypes/entity/sounds")
local tile_colors = require("prototypes/tile/tile-colors")
local Particles = {particle_sets = {}, entity_particle_sets = {character = {}, car = {}}}

local function water_effect()
  return {
    {
      type = "create-particle", probability = 1, affects_target = false, show_in_tooltip = false,
      particle_name = "tintable-water-particle", apply_tile_tint = "secondary",
      offset_deviation = {{-0.05, -0.05}, {0.05, 0.05}}, initial_height = 0, initial_height_deviation = 0.02,
      initial_vertical_speed = 0.05, initial_vertical_speed_deviation = 0.05, speed_from_center = 0.01,
      speed_from_center_deviation = 0.006, frame_speed = 1, frame_speed_deviation = 0,
      tail_length = 2, tail_length_deviation = 1, tail_width = 3,
    },
    {
      type = "create-particle", repeat_count = 10, repeat_count_deviation = 6, probability = 0.03,
      affects_target = false, show_in_tooltip = false, particle_name = "tintable-water-particle", apply_tile_tint = "primary",
      offsets = {{0, 0}, {0.01563, -0.09375}, {0.0625, 0.09375}, {-0.1094, 0.0625}},
      offset_deviation = {{-0.2969, -0.1992}, {0.2969, 0.1992}}, initial_height = 0, initial_height_deviation = 0.02,
      initial_vertical_speed = 0.053, initial_vertical_speed_deviation = 0.005, speed_from_center = 0.02,
      speed_from_center_deviation = 0.006, frame_speed = 1, frame_speed_deviation = 0,
      tail_length = 9, tail_length_deviation = 0, tail_width = 1,
    },
    {type = "play-sound", sound = sounds.small_splash},
  }
end

local function smoke(size)
  return {type = "create-trivial-smoke", smoke_name = "smoke-explosion-particle-" .. size,
    starting_frame_deviation = 0, offset_deviation = {{-0.03, -0.03}, {0.03, 0.03}}}
end

local minerals = {
  tan = {193,162,127}, white = {255,255,255}, grey = {177,183,187}, black = {50,50,50},
  purple = {169,177,239}, red = {185,107,105}, violet = {165,107,161}, dustyrose = {180,148,137},
  cream = {234,216,179}, brown = {162,117,88}, beige = {178,164,138}, aubergine = {126,115,156},
}
local function from_bytes(rgb)
  return {r = (rgb.r or rgb[1]) / 255, g = (rgb.g or rgb[2]) / 255, b = (rgb.b or rgb[3]) / 255, a = rgb.a or 1}
end
for name, rgb in pairs(minerals) do minerals[name] = from_bytes(rgb) end
local vegetation = {
  turquoise = {r = 0.2, g = 0.7, b = 0.7}, green = {r = 0.1, g = 0.5, b = 0.2},
  olive = {r = 0.3, g = 0.7, b = 0.2}, yellow = {r = 0.7, g = 0.7, b = 0.2},
  orange = {r = 0.7, g = 0.5, b = 0.2}, red = {r = 0.7, g = 0.2, b = 0.2},
  violet = {r = 0.7, g = 0.2, b = 0.7}, mauve = {r = 0.5, g = 0.2, b = 0.7},
  blue = {r = 0.2, g = 0.2, b = 0.7},
}
Particles.particle_tints_dirt_sand, Particles.particle_tints_vegetation = minerals, vegetation
local function color_for(biome)
  local color = tile_colors[biome.name]
  if color then return from_bytes(color) end
  if biome.group == "volcanic" then return minerals.black end
  if biome.group == "frozen" then return minerals.white end
  if biome.group == "grass" then return vegetation[biome.axis] or minerals.brown end
  if biome.group == "sand" or biome.group == "dirt" then return minerals[biome.axis] or minerals.brown end
  return minerals.brown
end

function Particles.make_particle(params)
  if not (params and params.name) then error("Для частицы не задано имя") end
  local p = {}
  for key, value in pairs(params) do p[key] = value end
  p.type = "optimized-particle"
  p.life_time = p.life_time or 900
  p.render_layer = p.render_layer or "projectile"
  p.render_layer_when_on_ground = p.render_layer_when_on_ground or "corpse"
  p.regular_trigger_effect_frequency = p.regular_trigger_effect_frequency or 2
  if p.ended_in_water_trigger_effect == nil then p.ended_in_water_trigger_effect = water_effect()
  elseif p.ended_in_water_trigger_effect == false then p.ended_in_water_trigger_effect = nil end
  return p
end

local above = "lower-object-above-shadow"
local function build_set(prefix, color)
  local set, registration = {}, {}
  local function add(key, suffix, picture, brightness, shift, opts)
    local tint = {r = 1, g = 1, b = 1, a = 1}
    if brightness then
      tint.r, tint.g, tint.b = color.r * brightness, color.g * brightness, color.b * brightness
      tint.a = (color.a or 1) * (opts.alpha or 1)
    end
    opts.alpha = nil
    opts.name = prefix .. "-" .. suffix
    opts.pictures = picture{tint = tint}
    if shift then opts.shadows = picture{tint = {r = 0, g = 0, b = 0}, shift = util.by_pixel(shift, 0)} end
    local p = Particles.make_particle(opts)
    set[key], registration[#registration + 1] = p, p
  end
  add("dust", "dust-particle", sheets.dust, 0.9, nil, {life_time = 30, ended_in_water_trigger_effect = false,
    movement_modifier = 0.1, movement_modifier_when_on_ground = 0, fade_away_duration = 40, render_layer = "lower-object"})
  add("dust_vehicle", "dust-vehicle-particle", sheets.dust, 0.6, nil, {life_time = 20, ended_in_water_trigger_effect = false,
    movement_modifier = 0.1, alpha = 0.502})
  add("dust_vehicle_front", "dust-tank-front-particle", sheets.dust, 0.6, nil, {life_time = 30, ended_in_water_trigger_effect = false,
    movement_modifier = 0.1, movement_modifier_when_on_ground = 0, render_layer = "lower-object", alpha = 0.502})
  add("tiny", "stone-particle-tiny", sheets.tiny, 1, 1, {})
  add("tiny_character", "stone-character-particle-tiny", sheets.tiny, 0.9, 1,
    {life_time = 20, ended_in_water_trigger_effect = false, render_layer = above})
  add("tiny_vehicle", "stone-vehicle-particle-tiny", sheets.tiny, 0.8, 1,
    {life_time = 30, ended_in_water_trigger_effect = false, render_layer = above})
  add("small", "stone-particle-small", sheets.small, 1, 1, {regular_trigger_effect = smoke("tiny")})
  add("small_vehicle", "stone-vehicle-particle-small", sheets.small, 0.9, 1,
    {life_time = 30, ended_in_water_trigger_effect = false, render_layer = above})
  add("medium", "stone-particle-medium", sheets.medium, 1, 1, {regular_trigger_effect = smoke("small")})
  add("medium_lower", "stone-lower-particle-medium", sheets.medium, 1, 1,
    {regular_trigger_effect = smoke("small"), ended_in_water_trigger_effect = false, render_layer = above})
  add("vegetation_small", "vegetation-particle-small-medium", sheets.vegetation, nil, 0.5, {ended_in_water_trigger_effect = false})
  add("vegetation_small_character", "vegetation-character-particle-small-medium", sheets.leaves, nil, nil,
    {life_time = 20, ended_in_water_trigger_effect = false, render_layer = above})
  add("splinter", "grass-wooden-splinter-particle-small", sheets.splinter, nil, 1, {ended_in_water_trigger_effect = false})
  data:extend(registration)
  return set
end

local function effect(particle, count, probability, height, speed, frames)
  return {type = "create-particle", repeat_count = count, particle_name = particle.name, probability = probability,
    initial_height = height, speed_from_center = 0.01, speed_from_center_deviation = 0,
    initial_vertical_speed = speed, frame_speed = frames, initial_vertical_speed_deviation = 0.05,
    offset_deviation = {{-0.2, -0.2}, {0.2, 0.2}}}
end
local function footsteps(set, grass)
  if grass then
    return {effect(set.vegetation_small_character, 5, 1, 0.1, 0.01, 0.4), effect(set.tiny_character, 4, 1, 0.1, 0.01, 0.4),
      effect(set.dust_vehicle, 2, 0.75, 0.1, 0.01, 0.4), effect(set.splinter, 1, 0.25, 0.1, 0.01, 0.4)}
  end
  return {effect(set.dust, 5, 1, 0.2, 0.02), effect(set.tiny_character, 1, 1, 0.1, 0.01, 0.4)}
end
local function tracks(set, grass)
  local function trail(particle, count, chance, end_y, side_x)
    local e = effect(particle, count, chance, 0.1, 0.02, 1)
    e.rotate_offsets = true
    e.offsets = end_y and {{0.7, end_y}, {-0.7, end_y}} or {
      {0.75, 1}, {-0.75, 1}, {side_x or 0.8, -0.5}, {-0.8, -0.5}, {0.8, -1}, {-0.8, -1}}
    return e
  end
  local tiny = trail(set.tiny_vehicle, grass and 2 or 4, 0.05)
  tiny.offset_deviation[1][2] = -0.25
  if not grass then
    return {trail(set.dust, 8, 0.3, 1), trail(set.dust_vehicle_front, 5, 0.3, -1), tiny, trail(set.small_vehicle, 3, 0.05)}
  end
  local dust = trail(set.dust, 5, 0.1, 1)
  dust.offsets = {{0.75, 1}, {-0.75, 1}, {0.8, -1}, {-0.8, -1}}
  dust.initial_height, dust.frame_speed = 0.2, nil
  dust.offset_deviation = {{-0.25, -0.25}, {0.25, 0.25}}
  return {tiny, trail(set.small, 2, 0.05, nil, 0.9), trail(set.vegetation_small, 7, 0.07), dust}
end

function Particles.add_tile_particles(biome)
  local key = biome.group .. (biome.axis and ("-" .. biome.axis) or "")
  local by_type = Particles.entity_particle_sets
  if not Particles.particle_sets[key] then
    local set = build_set(key, color_for(biome))
    local grass = biome.group == "grass"
    Particles.particle_sets[key] = set
    by_type.character[key] = {tiles = {}, actions = footsteps(set, grass)}
    by_type.car[key] = {tiles = {}, actions = tracks(set, grass)}
  end
  for _, sets in pairs(by_type) do table.insert(sets[key].tiles, biome.name) end
end

function Particles.apply_tile_particles()
  local function attach(kind, field)
    local visited = {}
    for _, proto in pairs(data.raw[kind]) do
      local triggers = proto[field]
      if triggers and not visited[triggers] then
        -- Several prototypes may already refer to the same movement list.
        -- Only append once; independent lists still own their effect tables.
        visited[triggers] = true
        for _, set in pairs(Particles.entity_particle_sets[kind]) do triggers[#triggers + 1] = table.deepcopy(set) end
      end
    end
  end
  attach("character", "synced_footstep_particle_triggers")
  attach("car", "track_particle_triggers")
end

return Particles
