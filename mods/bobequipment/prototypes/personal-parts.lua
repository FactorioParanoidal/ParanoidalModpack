-- Recipe IDs. Some of the technology IDs intentionally omit the mk prefix.
local parts = {
  port = {"personal-roboport-equipment", "personal-roboport-mk2-equipment", "bob-personal-roboport-mk3-equipment", "bob-personal-roboport-mk4-equipment"},
  armor = {"modular-armor", "power-armor", "power-armor-mk2", "bob-power-armor-mk3", "bob-power-armor-mk4", "bob-power-armor-mk5"},
  shield = {"energy-shield-equipment", "energy-shield-mk2-equipment"},
  battery = {"battery-equipment", "battery-mk2-equipment", "battery-mk3-equipment"},
  modular = {},
}
for tier = 1, 4 do parts.modular[tier] = "bob-personal-roboport-modular-equipment-" .. tier end
for _, part in ipairs({"antenna", "chargepad", "robot"}) do
  local base = "bob-personal-roboport-" .. part .. "-equipment"
  parts[part] = {base, base .. "-2", base .. "-3", base .. "-4"}
end
for tier = 3, 6 do parts.shield[tier] = "bob-energy-shield-mk" .. tier .. "-equipment" end
for tier = 4, 5 do parts.battery[tier] = "bob-battery-mk" .. tier .. "-equipment" end
local function family(stem, last)
  local base = stem .. "-equipment"
  local names = {base}
  for tier = 2, last do names[tier] = "bob-" .. base .. "-" .. tier end
  return names
end
parts.reactor = family("fission-reactor", 4)
parts.night = family("night-vision", 3)
parts.solar = family("solar-panel", 4)
parts.laser = family("personal-laser-defense", 6)
parts.legs = family("exoskeleton", 3)
return parts
