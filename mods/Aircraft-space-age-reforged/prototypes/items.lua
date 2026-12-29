local aircraft = require("shared.aircraft")
local ICONPATH = aircraft.path .. "graphics/icons/"

local function gun(name, icon, order, attack)
  return {
    type = "gun", name = name, icon = "__base__/graphics/icons/" .. icon .. ".png", icon_size = 64,
    hidden = true, subgroup = "gun", order = order, attack_parameters = attack, stack_size = 1
  }
end

-- Each weapon owns its sound, particle and position tables. Other mods may
-- edit a single weapon without affecting the rest of the aircraft family.
local function machine_gun(name, spec)
  local variations = {}
  for i = 1, 4 do
    variations[i] = {filename = "__base__/sound/fight/heavy-gunshot-" .. i .. ".ogg", volume = 0.8}
  end
  local order = "a[basic-clips]-c[" .. (spec.order_as or name) .. "]"
  return gun(name, "submachine-gun", order, {
    type = "projectile", ammo_category = "bullet", cooldown = spec.cooldown,
    movement_slow_down_factor = spec.slowdown, projectile_creation_distance = 0.65, range = spec.range,
    shell_particle = {
      name = "shell-particle", direction_deviation = 0.1, speed = spec.shell_speed, speed_deviation = 0.03,
      center = {0, 0}, creation_distance = -0.6875, starting_frame_speed = 0.4, starting_frame_speed_deviation = 0.1
    },
    sound = {variations = variations}
  })
end

local function rocket_launcher(name, cooldown, range)
  return gun(name, "rocket-launcher", "e[" .. name .. "]", {
    type = "projectile", ammo_category = "rocket", movement_slow_down_factor = 0.9, cooldown = cooldown,
    projectile_creation_distance = 0.6, range = range, projectile_center = {-0.17, 0},
    sound = {{filename = "__base__/sound/fight/rocket-launcher.ogg", volume = 0.7}}
  })
end

local planes = {}
for i, spec in ipairs(aircraft.aircraft) do
  planes[i] = {
    type = "item-with-entity-data", name = spec.name, place_result = spec.name,
    icon = aircraft.icon(spec, false), icon_size = 64, flags = {}, stack_size = 1,
    subgroup = "transport", order = "b[personal-transport]-" .. spec.order .. "[" .. spec.name .. "]"
  }
end
data:extend(planes)

data:extend({
-----------------------------------------------WEAPONS----------------------------------------------------
  machine_gun("aircraft-machine-gun", {cooldown = 3, slowdown = 0.5, shell_speed = 0.1, range = 30}),
  rocket_launcher("aircraft-rocket-launcher", 30, 35),
  machine_gun("cargo-plane-machine-gun", {cooldown = 3.5, slowdown = 0.8, shell_speed = 0.1, range = 15}),
  gun("aircraft-cannon", "tank-cannon", "z[tank]-a[cannon]", {
    type = "projectile", ammo_category = "cannon-shell", cooldown = 40, movement_slow_down_factor = 0.2,
    projectile_creation_distance = 1.6, projectile_center = {-0.15625, -0.07812}, range = 50,
    sound = {{filename = "__base__/sound/fight/tank-cannon.ogg", volume = 1}}
  }),
  machine_gun("flying-fortress-machine-gun", {
    cooldown = 2.5, slowdown = 0.2, shell_speed = 0.8, range = 40, order_as = "aircraft-machine-gun"
  }),
  rocket_launcher("flying-fortress-rocket-launcher", 20, 50),
  gun("napalm-launcher", "flamethrower", "e[napalm-launcher]", {
    type = "stream", ammo_category = "flamethrower", cooldown = 0.5, movement_slow_down_factor = 0.6,
    projectile_creation_distance = 0.6, gun_barrel_length = 0.8, gun_center_shift = {0, -1},
    range = 25, min_range = 3,
    cyclic_sound = {
      begin_sound = {{filename = "__base__/sound/fight/flamethrower-start.ogg", volume = 0.7}},
      middle_sound = {{filename = "__base__/sound/fight/flamethrower-mid.ogg", volume = 0.7}},
      end_sound = {{filename = "__base__/sound/fight/flamethrower-end.ogg", volume = 0.7}}
    }
  }),
-----------------------------------------------AMMO----------------------------------------------------
  { -- High explosive cannon shell
    type = "ammo",
    name = "high-explosive-cannon-shell",
    ammo_category = "cannon-shell",
    icon = ICONPATH .. "high_explosive_shell_icon.png",
    icon_size = 64,
    flags = {},
    ammo_type = {
      target_type = "direction",
      action = {
        type = "direct",
        action_delivery = {
          type = "projectile",
          projectile = "high-explosive-cannon-projectile",
          starting_speed = 1,
          direction_deviation = 0.1,
          range_deviation = 0.1,
          max_range = 160,
          min_range = 5,
          source_effects = {
            type = "create-explosion",
            entity_name = "explosion-gunshot"
          },
        }
      },
    },
    subgroup = "ammo",
    order = "d[cannon-shell]-c[explosive]",
    stack_size = 200
  },
  { -- Napalm
    type = "ammo",
    name = "napalm",
    ammo_category = "flamethrower",
    icon = ICONPATH .. "napalm-ammo.png",
    icon_size = 64,
    flags = {},
    ammo_type = {
      source_type = "vehicle",
      consumption_modifier = 1.5,
      target_type = "position",
      clamp_position = true,
      action = {
        type = "direct",
        action_delivery = {
          type = "stream",
          stream = "napalm-flamethrower-fire-stream",
          --max_length = 30,
          --duration = 320,
        }
      }
    },
    magazine_size = 100,
    subgroup = "ammo",
    order = "e[napalm]",
    stack_size = 100
  },
-----------------------------------------------EQUIPMENT----------------------------------------------------
  { -- Aircraft energy shield
    type = "item",
    name = "aircraft-energy-shield",
    icon = ICONPATH .. "aircraft_energy_shield_icon.png",
    icon_size = 64,
     place_as_equipment_result = "aircraft-energy-shield",
    flags = {},
    subgroup = "equipment",
    order = "b[shield]-c[aircraft-energy-shield]",
    stack_size = 10,
  },
  { -- Aircraft afterburner
    type = "item",
    name = "aircraft-afterburner",
    icon = ICONPATH .. "aircraft_afterburner_icon.png",
    icon_size = 64,
     place_as_equipment_result = "aircraft-afterburner",
    flags = {},
    subgroup = "equipment",
    order = "e[engine]-a[aircraft-afterburner]",
    stack_size = 10,
  },
})