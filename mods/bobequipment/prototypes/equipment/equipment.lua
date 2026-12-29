local p = require("prototypes.personal-parts")
local art = require("prototypes.personal-art")
local raw = data.raw
local function sprite(filename, width, height, scale)
  return {filename = filename, width = width, height = height, scale = scale, priority = "medium"}
end
local function device(kind, name, image, width, height, priority, buffer, limit)
  return {
    type = kind, name = name, sprite = image, shape = {width = width, height = height, type = "full"},
    energy_source = {type = "electric", usage_priority = priority, buffer_capacity = buffer, input_flow_limit = limit},
    categories = {"armor"},
  }
end

local function lookup(id) return {{0.5, "__core__/graphics/color_luts/" .. id .. ".png"}} end
local function night(tier, capacity, flow, power, darkness, lut)
  local image = sprite("__base__/graphics/equipment/night-vision-equipment.png", 128, 128, 0.5)
  local part = device("night-vision-equipment", p.night[tier], image, 2, 2, "primary-input", capacity, flow)
  part.energy_input, part.darkness_to_turn_on, part.color_lookup = power, darkness, lookup(lut)
  part.activate_sound = {filename = "__base__/sound/nightvision-on.ogg", volume = 0.5}
  part.deactivate_sound = {filename = "__base__/sound/nightvision-off.ogg", volume = 0.5}
  return part
end
raw["night-vision-equipment"][p.night[1]].color_lookup = lookup("lut-dawn")
data:extend({
  night(2, "180kJ", "360kW", "15kW", 0.4, "nightvision"),
  night(3, "240kJ", "480kW", "20kW", 0.05, "identity-lut"),
})

local shields = raw["energy-shield-equipment"]
shields[p.shield[1]].max_shield_value = 75
shields[p.shield[1]].sprite = sprite(art.shield(1), 64, 64)
shields[p.shield[2]].energy_per_shield = "20kJ"
shields[p.shield[2]].sprite = sprite(art.shield(2), 64, 64)
local function shield(tier, strength, capacity, flow)
  local part = device("energy-shield-equipment", p.shield[tier], sprite(art.shield(tier), 64, 64),
    2, 2, "primary-input", capacity, flow)
  part.max_shield_value, part.energy_per_shield = strength, "20kJ"
  return part
end
data:extend({
  shield(3, 300, "240kJ", "480kW"), shield(4, 500, "300kJ", "600kW"),
  shield(5, 800, "360kJ", "720kW"), shield(6, 1200, "420kJ", "840kW"),
})

-- The two original batteries keep the rest of their existing sprites.
local batteries = raw["battery-equipment"]
for tier = 1, 2 do
  local image = batteries[p.battery[tier]].sprite
  image.filename, image.height, image.width, image.scale = art.battery(tier), 64, 32, 1
end
batteries[p.battery[2]].energy_source.buffer_capacity = "50MJ"
local function battery(tier, capacity)
  return device("battery-equipment", p.battery[tier], sprite(art.battery(tier), 32, 64), 1, 2, "tertiary", capacity)
end
data:extend({battery(3, "120MJ"), battery(4, "300MJ"), battery(5, "1800MJ")})

local function panel(tier, power)
  local part = device("solar-panel-equipment", p.solar[tier], sprite(art.solar(tier), 32, 32), 1, 1, "primary-output")
  part.power = power
  return part
end
raw["solar-panel-equipment"][p.solar[1]].sprite = sprite(art.solar(1), 32, 32)
data:extend({panel(2, "45kW"), panel(3, "67.5kW"), panel(4, "100kW")})

local function reactor(tier, power)
  local part = device("generator-equipment", p.reactor[tier], sprite(art.reactor_tech(tier), 256, 256), 4, 4, "primary-output")
  part.power = power
  return part
end
local base_reactor = raw["generator-equipment"][p.reactor[1]]
base_reactor.sprite = sprite(art.reactor_tech(1), 256, 256)
base_reactor.power = "450kW"
data:extend({reactor(2, "1000kW"), reactor(3, "1600kW"), reactor(4, "2400kW")})

local base_laser = raw["active-defense-equipment"][p.laser[1]]
local multiplier = feature_flags.quality and 1 or 2
if not feature_flags.quality then base_laser.attack_parameters.damage_modifier = 2 end
local function laser(tier, capacity, consumption, gem, damage, cooldown, range)
  local part = device("active-defense-equipment", p.laser[tier], sprite(art.laser(tier), 128, 128),
    2, 2, "secondary-input", capacity)
  part.automatic = true
  part.attack_parameters = {
    type = "beam", cooldown = cooldown, damage_modifier = 4 * damage * multiplier, range = range, ammo_category = "laser",
    ammo_type = {
      energy_consumption = consumption,
      action = {{
        type = "direct",
        action_delivery = {
          type = "beam", beam = "bob-laser-beam-" .. gem, max_length = range,
          duration = cooldown, source_offset = {0, -1.31439},
        },
      }},
    },
  }
  return part
end
base_laser.sprite = sprite(art.laser(1), 128, 128)
data:extend({
  laser(2, "380kJ", "60kJ", "sapphire", 0.4, 36, 16),
  laser(3, "580kJ", "70kJ", "emerald", 0.55, 32, 17),
  laser(4, "820kJ", "80kJ", "amethyst", 0.7, 28, 18),
  laser(5, "1100kJ", "90kJ", "topaz", 0.85, 24, 19),
  laser(6, "1420kJ", "100kJ", "diamond", 1, 20, 20),
})

local function exoskeleton(tier, power, bonus)
  local image = sprite("__base__/graphics/equipment/exoskeleton-equipment.png", 128, 256, 0.5)
  local part = device("movement-bonus-equipment", p.legs[tier], image, 2, 4, "secondary-input")
  part.energy_consumption, part.movement_bonus = power, bonus
  return part
end
data:extend({exoskeleton(2, "300kW", 0.45), exoskeleton(3, "400kW", 0.6)})
