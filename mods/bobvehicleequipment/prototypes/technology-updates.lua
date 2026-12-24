local cost = require("__boblibrary__/equipment-cost")
local tech, technologies = bobmods.lib.tech, data.raw.technology
local prefix = "bob-vehicle-"
local shield = prefix .. "shield-equipment-"
if cost.alien_family() then
  cost.science(prefix .. "laser-defense-equipment-6", "blue", "orange", "green")
  cost.science(prefix .. "big-turret-equipment-4", "yellow", "orange", "space")
  cost.science(prefix .. "fission-cell-equipment-6", "blue", "red", "space")
  cost.science(prefix .. "fission-reactor-equipment-6", "blue", "red", "space")
  for _, family in ipairs({"shield", "battery"}) do
    local stem = prefix .. family .. "-equipment-"
    cost.science(stem .. 4, "blue", "orange")
    cost.science(stem .. 5, "purple", "yellow")
  end
  cost.science(shield .. 6, "green", "red", "space")
  if cost.science(prefix .. "battery-equipment-6", "green", "red") then
    cost.remove_gate(prefix .. "battery-equipment-6", "utility-science-pack")
  end
  cost.science(prefix .. "solar-panel-equipment-5", "orange", "purple")
  for _, name in ipairs({"big-turret-equipment-4", "fission-cell-equipment-5", "fission-reactor-equipment-5",
      "shield-equipment-4", "battery-equipment-4", "laser-defense-equipment-6"}) do
    cost.gate(prefix .. name, "bob-alien-research")
  end
elseif technologies["bob-productivity-module-5"] and technologies[shield .. 6] and bobmods.lib.item.exists("item", "space-science-pack") then
  tech.add_new_science_pack(shield .. 6, "space-science-pack", 1)
end
cost.shields(shield)
if mods.boblogistics then
  for _, port in ipairs({"roboport-equipment-1", "roboport-modular-equipment-1"}) do
    if technologies[prefix .. port] then tech.remove_science_pack(prefix .. port, "chemical-science-pack") end
  end
end
if technologies.laser and technologies.battery then
  cost.remove_gate("laser", "chemical-science-pack")
  tech.remove_science_pack("laser", "chemical-science-pack")
  cost.gate("laser", "battery")
end
if not mods.bobwarfare then cost.gate("laser-turret", "chemical-science-pack") end
