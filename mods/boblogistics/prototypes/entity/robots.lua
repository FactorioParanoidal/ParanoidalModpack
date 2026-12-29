local R = require("prototypes.robot-series")
local logistics = bobmods.logistics
local root = "__boblogistics__/graphics/entity/robots/"

-- Keep the named sprite builders: other data-stage consumers can ask for
-- independent sprites. An absent y is the first row, not an explicit offset.
local function logistic_sprite(level, y, frames)
  return {
    filename = root .. "logistic-robot-" .. level .. ".png", priority = "high",
    line_length = 16, width = 80, height = 84, shift = util.by_pixel(0, -3),
    direction_count = 16, y = y, frame_count = frames, scale = 0.5,
  }
end
local function logistic_shadow(y)
  return {
    filename = root .. "logistic-robot-shadow.png", priority = "high",
    line_length = 16, width = 115, height = 57, shift = util.by_pixel(31.75, 19.75),
    direction_count = 16, y = y, scale = 0.5, draw_as_shadow = true,
  }
end
function logistics.logistic_robot_idle(level) return logistic_sprite(level, 84) end
function logistics.logistic_robot_idle_with_cargo(level) return logistic_sprite(level) end
function logistics.logistic_robot_in_motion(level) return logistic_sprite(level, 252, 1) end
function logistics.logistic_robot_in_motion_with_cargo(level) return logistic_sprite(level, 168) end
function logistics.logistic_robot_shadow_idle() return logistic_shadow(57) end
function logistics.logistic_robot_shadow_idle_with_cargo() return logistic_shadow() end
function logistics.logistic_robot_shadow_in_motion() return logistic_shadow(171) end
function logistics.logistic_robot_shadow_in_motion_with_cargo() return logistic_shadow(114) end

local function resistance(kind, decrease, percent)
  return { type = kind, decrease = decrease, percent = percent }
end
local function skin(bot, kind, tier)
  bot.icon = R.icon(kind, tier)
  if kind == "logistic" then
    bot.idle = logistics.logistic_robot_idle(tier)
    bot.idle_with_cargo = logistics.logistic_robot_idle_with_cargo(tier)
    bot.in_motion = logistics.logistic_robot_in_motion(tier)
    bot.in_motion_with_cargo = logistics.logistic_robot_in_motion_with_cargo(tier)
  else
    bot.idle = logistics.construction_robot_idle(tier)
    bot.in_motion = logistics.construction_robot_in_motion(tier)
    bot.working = logistics.construction_robot_working(tier)
  end
end

local function variant(kind, tier, spec)
  local name = R.robot(kind, tier)
  spec.name, spec.minable = name, { result = name }
  skin(spec, kind, tier)
  spec.factoriopedia_simulation = {
    init = string.format([[
          game.simulation.camera_position = {0, -1}
          game.surfaces[1].create_entity{name = "%s", position = {0, 0}}
        ]], name),
  }
  if tier < 5 then
    spec.next_upgrade = R.robot(kind, tier + 1)
  else
    spec.max_energy, spec.energy_per_tick, spec.energy_per_move = "1500kJ", "0J", "0J"
  end
  -- Preserve the donor's nested fields (including extra resistances) and
  -- copy its shadows. Do not link the donor to tier 2 until after the merge.
  local id = R.robot(kind, 1)
  return util.merge({ data.raw[id][id], spec })
end

local bot = data.raw["logistic-robot"]["logistic-robot"]
skin(bot, "logistic", 1)
bot.icon_size = 32
bot.shadow_idle = logistics.logistic_robot_shadow_idle()
bot.shadow_in_motion = logistics.logistic_robot_shadow_in_motion()
bot.shadow_idle_with_cargo = logistics.logistic_robot_shadow_idle_with_cargo()
bot.shadow_in_motion_with_cargo = logistics.logistic_robot_shadow_in_motion_with_cargo()
bot.fast_replaceable_group = "logistic-robot"
table.insert(bot.resistances, resistance("poison", 0, 60))

local function high_logistic(tier)
  return variant("logistic", tier, {
    max_health = 175, max_payload_size = 11, speed = 0.12, max_energy = "3750kJ", energy_per_tick = "95J",
    resistances = {
      resistance("fire", 12, 90), resistance("electric", 20, 90),
      resistance("acid", 12, 70), resistance("poison", 0, 90),
    },
  })
end
data:extend({
  variant("logistic", 2, {
    max_health = 125, max_payload_size = 3, speed = 0.07, max_energy = "2250kJ", energy_per_tick = "65J",
    resistances = {
      resistance("fire", 4, 85), resistance("electric", 6, 60), resistance("acid", 4, 60), resistance("poison", 0, 70),
    },
  }),
  variant("logistic", 3, {
    max_health = 150, max_payload_size = 6, speed = 0.09, max_energy = "3000kJ", energy_per_tick = "80J",
    resistances = {
      resistance("fire", 8, 85), resistance("electric", 12, 75), resistance("acid", 8, 65), resistance("poison", 0, 80),
    },
  }),
  high_logistic(4), high_logistic(5),
})
bot.next_upgrade = R.robot("logistic", 2)

local function construction_sprite(level, y)
  return {
    filename = root .. "construction-robot-" .. level .. ".png", priority = "high",
    line_length = 16, width = 66, height = 76, shift = util.by_pixel(0, -4.5),
    direction_count = 16, y = y, scale = 0.5,
  }
end
function logistics.construction_robot_idle(level) return construction_sprite(level) end
function logistics.construction_robot_in_motion(level) return construction_sprite(level, 76) end
function logistics.construction_robot_working(level)
  return {
    filename = root .. "construction-robot-working-" .. level .. ".png", priority = "high",
    line_length = 2, width = 57, height = 74, frame_count = 2, shift = util.by_pixel(-0.25, -5),
    direction_count = 16, animation_speed = 0.3, scale = 0.5,
  }
end
local function construction_shadow()
  return {
    filename = root .. "construction-robot-shadow.png", priority = "high",
    line_length = 16, width = 104, height = 49, shift = util.by_pixel(33.5, 18.75),
    direction_count = 16, scale = 0.5, draw_as_shadow = true,
  }
end
function logistics.construction_robot_shadow_idle() return construction_shadow() end
function logistics.construction_robot_shadow_in_motion() return construction_shadow() end
function logistics.construction_robot_shadow_working()
  local sprite = construction_shadow()
  sprite.stripes = util.multiplystripes(2, { { filename = sprite.filename, width_in_frames = 16, height_in_frames = 1 } })
  sprite.filename, sprite.frame_count = nil, 2
  return sprite
end

bot = data.raw["construction-robot"]["construction-robot"]
skin(bot, "construction", 1)
bot.icon_size = 32
bot.shadow_idle = logistics.construction_robot_shadow_idle()
bot.shadow_in_motion = logistics.construction_robot_shadow_in_motion()
bot.shadow_working = logistics.construction_robot_shadow_working()
bot.fast_replaceable_group = "construction-robot"
table.insert(bot.resistances, resistance("poison", 0, 60))
table.insert(bot.resistances, resistance("explosion", 0, 40))

local function high_construction(tier)
  return variant("construction", tier, {
    max_health = 1000, max_payload_size = 6, speed = 0.15, max_energy = "3750kJ", energy_per_tick = "80J",
    resistances = {
      resistance("fire", 0, 100), resistance("electric", 25, 95), resistance("acid", 12, 85),
      resistance("poison", 0, 95), resistance("explosion", 0, 80),
    },
  })
end
data:extend({
  variant("construction", 2, {
    max_health = 300, max_payload_size = 2, speed = 0.09, max_energy = "3250kJ", energy_per_tick = "60J",
    resistances = {
      resistance("fire", 4, 85), resistance("electric", 6, 80), resistance("acid", 4, 60),
      resistance("poison", 0, 80), resistance("explosion", 0, 60),
    },
  }),
  variant("construction", 3, {
    max_health = 600, max_payload_size = 4, speed = 0.12, max_energy = "3500kJ", energy_per_tick = "75J",
    resistances = {
      resistance("fire", 8, 90), resistance("electric", 12, 90), resistance("acid", 8, 65),
      resistance("poison", 0, 90), resistance("explosion", 0, 70),
    },
  }),
  high_construction(4), high_construction(5),
})
bot.next_upgrade = R.robot("construction", 2)
