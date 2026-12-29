local p = require("prototypes.personal-parts")
local art = require("prototypes.personal-art")
local technologies, tech = data.raw.technology, bobmods.lib.tech
local chemical, military = "chemical-science-pack", "military-science-pack"
local production, utility, space = "production-science-pack", "utility-science-pack", "space-science-pack"
local cpu, structure = "processing-unit", "low-density-structure"

local function icons(path, size)
  return tech.technology_icon_constant({icon = path, icon_size = size},
    "__core__/graphics/icons/technology/constants/constant-equipment.png")
end
local function image(family, tier)
  if family == p.shield then return icons(art.shield_tech(tier), 128) end
  if family == p.battery then return icons(art.battery_icon(tier), 64) end
  if family == p.reactor then return icons(art.reactor_tech(tier), 256) end
  if family == p.laser then return icons(art.laser(tier), 128) end
  return icons("__base__/graphics/technology/" .. family[1] .. ".png", 256)
end
-- Shield and late battery technologies do not share their recipe IDs.
local function owner(family, tier)
  if family == p.shield and tier >= 3 then return "bob-energy-shield-equipment-" .. tier end
  if family == p.battery and tier >= 4 then return "bob-battery-equipment-" .. tier end
  return family[tier]
end
local function research(family, tier, parents, count, time, ...)
  local packs = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}}
  for i = 1, select("#", ...) do packs[i + 2] = {select(i, ...), 1} end
  local prototype = {
    type = "technology", name = owner(family, tier), icons = image(family, tier), prerequisites = parents,
    effects = {{type = "unlock-recipe", recipe = family[tier]}}, unit = {count = count, time = time, ingredients = packs},
  }
  if family ~= p.shield and family ~= p.battery then
    prototype.localised_name = {"", {"technology-name." .. family[1]}, " " .. tier}
  end
  if family ~= p.shield and family ~= p.reactor then
    local description = family == p.laser and "laser-defense-equipment" or family[1]
    prototype.localised_description = {"technology-description." .. description}
  end
  return prototype
end

local shield = p.shield
technologies[shield[2]].icons = image(shield, 2)
tech.remove_prerequisite(shield[2], structure)
tech.add_prerequisite(shield[2], "productivity-module")
data:extend({
  research(shield, 3, {shield[2], "productivity-module-2", production, cpu}, 250, 30, chemical, military, production),
  research(shield, 4, {owner(shield, 3), "productivity-module-3"}, 300, 45, chemical, military, production),
  research(shield, 5, {owner(shield, 4), utility}, 350, 45, chemical, military, production, utility),
  research(shield, 6, {owner(shield, 5), space}, 400, 45, chemical, military, production, utility, space),
})

local battery = p.battery
technologies[battery[1]].icons = image(battery, 1)
technologies[battery[2]].icons = image(battery, 2)
tech.remove_prerequisite(battery[2], structure)
data:extend({
  research(battery, 3, {battery[2], production}, 150, 30, chemical, production),
  research(battery, 4, {cpu, battery[3], utility}, 200, 45, chemical, production, utility),
  research(battery, 5, {owner(battery, 4), space}, 250, 45, chemical, production, utility, space),
})

local reactor = p.reactor
technologies[reactor[1]].icons = image(reactor, 1)
tech.remove_science_pack(reactor[1], utility)
tech.remove_prerequisite(reactor[1], utility)
tech.add_science_pack(reactor[1], production, 1)
tech.add_prerequisite(reactor[1], production)
data:extend({
  research(reactor, 2, {reactor[1], structure}, 250, 45, military, chemical, production),
  research(reactor, 3, {reactor[2], utility}, 300, 45, military, chemical, production, utility),
  research(reactor, 4, {reactor[3], space}, 350, 45, military, chemical, production, utility, space),
})

local night = p.night
technologies[night[1]].icons = image(night, 1)
data:extend({
  research(night, 2, {chemical, night[1]}, 50, 30, chemical),
  research(night, 3, {cpu, night[2], production}, 50, 45, chemical, production),
})

local solar = p.solar
technologies[solar[1]].icons = image(solar, 1)
data:extend({
  research(solar, 2, {chemical, solar[1]}, 100, 30, chemical),
  research(solar, 3, {solar[2], cpu, production}, 100, 30, chemical, production),
  research(solar, 4, {solar[3], utility}, 100, 45, chemical, production, utility),
})

local laser = p.laser
technologies[laser[1]].icons = image(laser, 1)
tech.remove_prerequisite(laser[1], structure)
tech.remove_prerequisite(laser[1], "military-3")
tech.remove_prerequisite(laser[1], "power-armor")
tech.add_prerequisite(laser[1], "modular-armor")
if not mods.bobwarfare then
  tech.remove_prerequisite(laser[1], "laser-turret")
  tech.add_prerequisite(laser[1], military)
  tech.add_prerequisite(laser[1], "laser")
  tech.remove_science_pack("laser", chemical)
  tech.remove_prerequisite("laser", chemical)
  tech.add_prerequisite("laser-turret", chemical)
end
tech.remove_science_pack("laser-shooting-speed-1", chemical)
tech.remove_science_pack("laser-weapons-damage-1", chemical)
tech.remove_science_pack(laser[1], chemical)
data:extend({
  research(laser, 2, {"military-3", laser[1]}, 150, 30, military, chemical),
  research(laser, 3, {laser[2]}, 200, 30, military, chemical),
  research(laser, 4, {laser[3], cpu, production}, 250, 30, military, chemical, production),
  research(laser, 5, {laser[4], "military-4"}, 300, 30, chemical, military, production, utility),
  research(laser, 6, {laser[5], "speed-module-3", "efficiency-module-3"}, 350, 30, chemical, military, production, utility),
})

local legs = p.legs
tech.remove_prerequisite(legs[1], cpu)
tech.add_prerequisite(legs[1], "advanced-circuit")
technologies[legs[1]].icons = image(legs, 1)
data:extend({
  research(legs, 2, {legs[1], cpu, "speed-module-2"}, 75, 30, chemical),
  research(legs, 3, {legs[2], "speed-module-3"}, 100, 30, chemical, production),
})
