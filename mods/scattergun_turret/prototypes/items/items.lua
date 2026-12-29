local sounds = require("__base__.prototypes.item_sounds")
local families = require("prototypes.turret-families")
local items = {}

local function item(stem, subgroup, order, sound, weight)
  local name = "w93-" .. stem
  local move = sounds[sound .. "_inventory_move"]
  local prototype = {
    type = "item",
    name = name,
    icon = "__scattergun_turret__/graphics/icons/" .. stem .. ".png",
    icon_size = 64,
    subgroup = subgroup,
    order = order .. "[" .. name .. "]",
    inventory_move_sound = move,
    pick_sound = sounds[sound .. "_inventory_pickup"],
    drop_sound = move,
    stack_size = 50,
    weight = weight * kg,
  }
  items[#items + 1] = prototype
  return prototype
end

local function placeable(stem, subgroup, order, sound, weight)
  local prototype = item(stem, subgroup, order, sound, weight)
  prototype.place_result = prototype.name
  return prototype
end

local scattergun = placeable("scattergun-turret", "turret", "b[turret]-aa", "turret", 20)
scattergun.icon_size = 32
scattergun.order = "b[turret]-aa[scattergun-turret]"
for _, family in ipairs(families) do
  local stem = family.name .. "-turret"
  if family.kind == "radar" then
    placeable(stem, "defensive-structure", "d[radar]-b", "metal_large", 40)
    placeable(stem .. "2", "defensive-structure", "d[radar]-c", "metal_large", 40)
  else
    placeable(stem, "modular-turrets-combat", "j[modular-turrets-combat]-" .. family.order, "turret", 40)
    placeable(stem .. "2", "modular-turrets2-combat", "k[modular-turrets2-combat]-" .. family.order, "turret", 40)
  end
end

local function component(stem, order, sound)
  return item("modular-" .. stem, "modular-turrets", "h[modular-turrets]-" .. order, sound, 20)
end
component("turret-base", "a", "metal_large")
component("turret2-base", "b", "metal_large")
for _, family in ipairs(families) do
  local sound = family.kind == "ammo-turret" and "metal_small" or "electric_small"
  local head = component("gun-" .. family.name, family.head_order, sound)
  if family.name == "hmg" then
    head.type = "gun"
    head.attack_parameters = {
      type = "projectile",
      ammo_category = "bullet",
      cooldown = 10,
      movement_slow_down_factor = 0.75,
      damage_modifier = 2,
      shell_particle = {
        name = "shell-particle", direction_deviation = 0.1, speed = 0.1, speed_deviation = 0.03,
        center = {0, 0.1}, creation_distance = -0.5,
        starting_frame_speed = 0.4, starting_frame_speed_deviation = 0.1,
      },
      projectile_creation_distance = 1.125,
      range = 30,
      sound = {filename = "__scattergun_turret__/sound/hmg-turret-fire.ogg", volume = 0.8},
    }
  elseif family.name == "tlaser" then
    head.place_as_equipment_result = head.name
  elseif family.second_head_order then
    component("gun-" .. family.name .. "2", family.second_head_order, sound)
  end
end

local inserter = placeable("hardened-inserter", "inserter", "c[long-handed-inserter]-a", "inserter", 20)
inserter.icon_mipmaps = 4
items[#items + 1] = {type = "item-subgroup", name = "modular-turrets", group = "intermediate-products", order = "h"}
items[#items + 1] = {type = "item-subgroup", name = "modular-turrets-combat", group = "combat", order = "j"}
items[#items + 1] = {type = "item-subgroup", name = "modular-turrets2-combat", group = "combat", order = "k"}
data:extend(items)
