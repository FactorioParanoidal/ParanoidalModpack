local p = require("prototypes.personal-parts")
local art = require("prototypes.personal-art")
local items = data.raw.item
local function sound(id, action, volume)
  return {filename = "__base__/sound/item/" .. id .. "-inventory-" .. action .. ".ogg", volume = volume}
end
local function device(name, icon, size, order, weight, sound_id, move, pick, description, subgroup)
  return {
    type = "item", name = name, place_as_equipment_result = name, icon = icon, icon_size = size,
    subgroup = subgroup or "equipment", order = order, stack_size = 20, weight = weight,
    localised_description = description and {"item-description." .. description},
    drop_sound = sound(sound_id, "move", move), inventory_move_sound = sound(sound_id, "move", move),
    pick_sound = sound(sound_id, "pickup", pick),
  }
end
local function letter(tier) return string.char(96 + tier) end

items[p.reactor[1]].order = "a[energy-source]-b[fission-reactor-1]"
items[p.night[1]].order = "f[night-vision]-a[night-vision-equipment-1]"
items[p.night[1]].subgroup = "equipment"
items[p.solar[1]].order = "a[energy-source]-a[solar-panel-1]"
items[p.laser[1]].order = "d[active-defense]-a[personal-laser-defense-equipment-1]"
items[p.legs[1]].order = "e[exoskeleton]-a[exoskeleton-equipment-1]"
items[p.legs[1]].subgroup = "equipment"
items["belt-immunity-equipment"].subgroup = "equipment"
items["belt-immunity-equipment"].weight = 50000
for tier = 1, 2 do
  local shield = items[p.shield[tier]]
  shield.icon, shield.icon_size, shield.weight = art.shield(tier), 64, 40000
end
items["discharge-defense-equipment"].weight = 250000
local shields = {}
for tier = 3, 6 do
  shields[#shields + 1] = device(p.shield[tier], art.shield(tier), 64,
    "a[shield]-" .. letter(tier) .. "[energy-shield-equipment-mk" .. tier .. "]", 40000,
    "energy-shield", 0.4, 0.4, "energy-shield-equipment", "military-equipment")
end
data:extend(shields)

for tier = 1, 2 do
  local battery = items[p.battery[tier]]
  battery.icon, battery.icon_size = art.battery_icon(tier), 64
  if tier == 1 then battery.weight = 100000 end
end
local batteries = {}
for tier = 3, 5 do
  batteries[#batteries + 1] = device(p.battery[tier], art.battery_icon(tier), 64,
    "c[battery]-" .. letter(tier) .. "[battery-mk" .. tier .. "-equipment]", 100000, "electric-small", 1, 0.7)
end
data:extend(batteries)

items[p.reactor[1]].icon = art.reactor(1)
items[p.night[1]].weight = 50000
local power = {}
for tier = 2, 4 do
  power[#power + 1] = device(p.reactor[tier], art.reactor(tier), nil, "a[energy-source]-b[fission-reactor-" .. tier .. "]",
    250000, "reactor", 0.7, 0.6, "fission-reactor-equipment")
end
for tier = 2, 3 do
  power[#power + 1] = device(p.night[tier], "__base__/graphics/icons/night-vision-equipment.png", 64,
    "f[night-vision]-" .. letter(tier) .. "[night-vision-equipment-" .. tier .. "]", 50000,
    "electric-small", 1, 0.7, "night-vision-equipment")
end
data:extend(power)

local base_solar = items[p.solar[1]]
base_solar.icon, base_solar.icon_size, base_solar.weight = art.solar(1), 32, 50000
local panels = {}
for tier = 2, 4 do
  panels[#panels + 1] = device(p.solar[tier], art.solar(tier), 32, "a[energy-source]-a[solar-panel-" .. tier .. "]",
    50000, "electric-large", 0.7, 0.7, "solar-panel-equipment")
end
data:extend(panels)

local base_laser = items[p.laser[1]]
base_laser.icon, base_laser.icon_size = art.laser(1), 128
items[p.legs[1]].weight = 50000
local defense = {}
for tier = 2, 6 do
  defense[#defense + 1] = device(p.laser[tier], art.laser(tier), 128,
    "d[active-defense]-a[personal-laser-defense-equipment-" .. tier .. "]", 200000, "turret", 0.6, 0.5, nil, "military-equipment")
end
for tier = 2, 3 do
  defense[#defense + 1] = device(p.legs[tier], "__base__/graphics/icons/exoskeleton-equipment.png", 64,
    "e[exoskeleton]-a[exoskeleton-equipment-" .. tier .. "]", 50000, "exoskeleton", 0.6, 0.6, "exoskeleton-equipment")
end
data:extend(defense)
