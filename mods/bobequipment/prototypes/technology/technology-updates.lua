local cost = require("__boblibrary__/equipment-cost")
local tech, technologies = bobmods.lib.tech, data.raw.technology
local function remove_pack(name, pack)
  if technologies[name] then tech.remove_science_pack(name, pack) end
end
if mods.boblogistics or mods.bobplates then
  remove_pack("exoskeleton-equipment", "chemical-science-pack")
  cost.remove_gate("exoskeleton-equipment", "processing-unit")
end
if mods.boblogistics then
  cost.remove_gate("personal-roboport-equipment", "chemical-science-pack")
  remove_pack("personal-roboport-equipment", "chemical-science-pack")
  remove_pack("bob-personal-roboport-modular-equipment-1", "chemical-science-pack")
end
local port = "personal-roboport-mk2-equipment"
if technologies[port] and technologies["chemical-science-pack"] then
  remove_pack(port, "utility-science-pack")
  tech.replace_prerequisite(port, "utility-science-pack", "chemical-science-pack")
  tech.set_science_pack_count(port, 100)
end
local shield = "bob-energy-shield-equipment-"
if cost.alien_family() then
  cost.science(shield .. 4, "blue", "orange")
  if cost.science("bob-battery-equipment-4", "blue", "orange") then
    cost.remove_gate("bob-battery-equipment-4", "production-science-pack")
  end
  cost.science(shield .. 5, "purple", "yellow")
  cost.science("bob-battery-equipment-5", "purple", "yellow", "space")
  cost.science("bob-fission-reactor-equipment-3", "yellow", "green")
  cost.science(shield .. 6, "green", "red", "space")
  cost.science("bob-fission-reactor-equipment-4", "blue", "red", "space")
  cost.science("bob-personal-laser-defense-equipment-6", "blue", "orange", "green")
  for _, name in ipairs({shield .. 4, "bob-battery-equipment-4", "bob-fission-reactor-equipment-3",
      "bob-personal-laser-defense-equipment-6"}) do cost.gate(name, "bob-alien-research") end
elseif technologies["bob-productivity-module-5"] and technologies[shield .. 6] and bobmods.lib.item.exists("item", "space-science-pack") then
  tech.add_new_science_pack(shield .. 6, "space-science-pack", 1)
end
cost.shields(shield)
if mods["space-age"] then
  cost.remove_gate("battery-mk2-equipment", "utility-science-pack")
  remove_pack("battery-mk2-equipment", "utility-science-pack")
end
