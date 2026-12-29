local sounds = require("__base__.prototypes.entity.sounds")
local hit_effects = require("__base__.prototypes.entity.hit-effects")
if settings.startup["bobmods-warfare-robotupdate"].value ~= true then return end

local robots = require("prototypes.combat-robots")
local icons = "__bobwarfare__/graphics/icons/"
local graphics = "__bobwarfare__/graphics/entities/robots/"
function bobmods.warfare.robot_shadow()
  return {
    filename = graphics .. "robot-shadow.png", priority = "high",
    width = 52, height = 37, frame_count = 1, direction_count = 1,
  }
end
function bobmods.warfare.robot_picture(filename)
  return {filename = filename, priority = "high", width = 32, height = 32, frame_count = 1, direction_count = 1}
end

local function move() return {filename = "__base__/sound/item/robotic-inventory-move.ogg", volume = 0.8} end
local function pick() return {filename = "__base__/sound/item/robotic-inventory-pickup.ogg", volume = 0.5} end
local function robot_item(robot, sprite, order)
  return {
    type = "item", name = robot.name, icon = icons .. sprite .. ".png", icon_size = 32,
    subgroup = "bob-combat-robots", order = order, stack_size = 50, weight = 10000,
    drop_sound = move(), inventory_move_sound = move(), pick_sound = pick(),
  }
end
local function recipe(name, time, ingredients)
  return {
    type = "recipe", name = name, enabled = false, energy_required = time, ingredients = ingredients,
    results = {{type = "item", name = name, amount = 1}},
  }
end

-- The three original capsules already exist. Publish their robot pairs
-- before replacing icons, then register Warfare's own laser capsule.
local capsules = data.raw.capsule
capsules["destroyer-capsule"].weight = 50000
local prototypes = {}
for tier = 1, 3 do
  local robot = robots[tier]
  prototypes[#prototypes + 1] = robot_item(robot, robot.tech, "e-a-" .. string.char(96 + tier))
  prototypes[#prototypes + 1] = recipe(robot.name, 3, {})
end
data:extend(prototypes)
for tier = 1, 3 do
  local kind = robots[tier].tech
  local capsule = capsules[kind .. "-capsule"]
  capsule.icon = nil
  capsule.icons = {
    {icon = icons .. kind .. "-capsule.png", icon_size = 32},
    {icon = "__base__/graphics/icons/" .. kind .. ".png", icon_size = 64, scale = 0.75 * 0.5},
  }
end

local laser = robots[4]
local capsule = "bob-laser-robot-capsule"
local capsule_icon = icons .. "laser-robot-capsule.png"
local laser_icon = icons .. "laser-robot.png"
local entity = "bob-laser-robot-entity"
data:extend({
  robot_item(laser, "laser-robot", "e-a-d"),
  recipe(laser.name, 3, {}),
  recipe(capsule, 1, {{type = "item", name = laser.name, amount = 5}}),
  {
    type = "capsule", name = capsule,
    icons = {{icon = capsule_icon, icon_size = 32}, {icon = laser_icon, icon_size = 32, scale = 0.75}},
    capsule_action = {
      type = "throw",
      attack_parameters = {
        type = "projectile", activation_type = "throw", ammo_category = "capsule", cooldown = 30,
        projectile_creation_distance = 0.6, range = 25,
        ammo_type = {
          target_type = "position",
          action = {type = "direct", action_delivery = {type = "projectile", projectile = capsule, starting_speed = 0.3}},
        },
      },
    },
    subgroup = "capsule", order = "g[laser-robot]-b[capsule]", stack_size = 100, weight = 50000,
    drop_sound = move(), inventory_move_sound = move(), pick_sound = pick(),
  },
  {
    type = "projectile", name = capsule, flags = {"not-on-map"}, acceleration = 0.005,
    action = {
      type = "direct",
      action_delivery = {
        type = "instant",
        target_effects = {
          type = "create-entity", show_in_tooltip = true, entity_name = entity,
          offsets = {{-0.7, -0.7}, {-0.7, 0.7}, {0.7, -0.7}, {0.7, 0.7}, {0, 0}},
        },
      },
    },
    light = {intensity = 0.5, size = 4},
    animation = {filename = capsule_icon, frame_count = 1, width = 32, height = 32, priority = "high"},
    shadow = {filename = graphics .. "combat-robot-capsule-shadow.png", frame_count = 1, width = 32, height = 32, priority = "high"},
    smoke = capsule_smoke, hidden = true,
  },
  {
    type = "combat-robot", name = entity, localised_name = {"item-name.bob-laser-robot"}, icon = laser_icon, icon_size = 32,
    flags = {"placeable-player", "player-creation", "placeable-off-grid", "not-on-map", "not-repairable"},
    resistances = {
      {type = "fire", percent = 95}, {type = "acid", decrease = 0, percent = 90}, {type = "poison", decrease = 0, percent = 99},
    },
    subgroup = "capsule", order = "g[laser-robot]-a[robot]", max_health = 150, alert_when_damaged = false,
    collision_box = {{0, 0}, {0, 0}}, selection_box = {{-0.5, -1.5}, {0.5, -0.5}},
    hit_visualization_box = {{-0.1, -1.4}, {0.1, -1.3}}, damaged_trigger_effect = hit_effects.flying_robot(),
    dying_explosion = "explosion", time_to_live = 60 * 60 * 10, speed = 0.05, follows_player = true,
    friction = 0.01, range_from_player = 6.0, working_sound = sounds.flying_robot(),
    destroy_action = {
      type = "direct", action_delivery = {type = "instant", source_effects = {type = "create-entity", entity_name = "explosion"}},
    },
    attack_parameters = {
      type = "beam", ammo_category = "laser", cooldown = 20, range = 20, damage_modifier = 10,
      sound = make_laser_sounds(),
      ammo_type = {
        action = {
          type = "direct",
          action_delivery = {
            type = "beam", beam = "bob-laser-beam-sapphire", max_length = 25, duration = 20, source_offset = {0.15, -0.5},
          },
        },
      },
    },
    water_reflection = robot_reflection(1.2),
    idle = bobmods.warfare.robot_picture(graphics .. "laser-robot.png"),
    in_motion = bobmods.warfare.robot_picture(graphics .. "laser-robot.png"),
    shadow_idle = bobmods.warfare.robot_shadow(), shadow_in_motion = bobmods.warfare.robot_shadow(),
  },
  {
    type = "technology", name = laser.tech, icon = laser_icon, icon_size = 32,
    effects = {{type = "unlock-recipe", recipe = laser.name}, {type = "unlock-recipe", recipe = capsule}},
    prerequisites = {"destroyer", "production-science-pack"},
    unit = {
      count = 500, time = 30,
      ingredients = {
        {"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1},
        {"military-science-pack", 1}, {"production-science-pack", 1}, {"utility-science-pack", 1},
      },
    },
    order = "e-p-b-c",
  },
})

local combat = data.raw["combat-robot"]
table.insert(combat.defender.resistances, {type = "poison", percent = 95})
table.insert(combat.distractor.resistances, {type = "poison", percent = 85})
table.insert(combat.destroyer.resistances, {type = "poison", percent = 97})
combat.defender.attack_parameters.ammo_type.action.action_delivery.target_effects = {
  {type = "create-entity", entity_name = "explosion-hit"},
  {type = "damage", damage = {amount = 8, type = "physical"}},
  {type = "damage", damage = {amount = 2, type = "bob-pierce"}},
}
combat.distractor.attack_parameters.damage_modifier = 4
combat.destroyer.attack_parameters.damage_modifier = 8
