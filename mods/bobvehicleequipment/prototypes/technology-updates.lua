local p = require("prototypes.vehicle-parts")
local cost = require("__boblibrary__/equipment-cost")
local tech, technologies = bobmods.lib.tech, data.raw.technology
if cost.alien_family() then
  cost.science(p.laser[6], "blue", "orange", "green")
  cost.science(p.turret[4], "yellow", "orange", "space")
  cost.science(p.cell[6], "blue", "red", "space")
  cost.science(p.reactor[6], "blue", "red", "space")
  for _, family in ipairs({p.shield, p.battery}) do
    cost.science(family[4], "blue", "orange")
    cost.science(family[5], "purple", "yellow")
  end
  cost.science(p.shield[6], "green", "red", "space")
  if cost.science(p.battery[6], "green", "red") then cost.remove_gate(p.battery[6], "utility-science-pack") end
  cost.science(p.solar[5], "orange", "purple")
  for _, name in ipairs({p.turret[4], p.cell[5], p.reactor[5], p.shield[4], p.battery[4], p.laser[6]}) do
    cost.gate(name, "bob-alien-research")
  end
elseif technologies["bob-productivity-module-5"] and technologies[p.shield[6]] and bobmods.lib.item.exists("item", "space-science-pack") then
  tech.add_new_science_pack(p.shield[6], "space-science-pack", 1)
end
cost.shields("bob-vehicle-shield-equipment-")
if mods.boblogistics then
  for _, name in ipairs({p.port[1], p.modular[1]}) do
    if technologies[name] then tech.remove_science_pack(name, "chemical-science-pack") end
  end
end
if technologies.laser and technologies.battery then
  cost.remove_gate("laser", "chemical-science-pack")
  tech.remove_science_pack("laser", "chemical-science-pack")
  cost.gate("laser", "battery")
end
if not mods.bobwarfare then cost.gate("laser-turret", "chemical-science-pack") end
