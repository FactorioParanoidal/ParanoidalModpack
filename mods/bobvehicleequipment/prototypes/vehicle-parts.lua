-- The first modular roboport parts have no numeric suffix. The combined
-- port, its technology and all other tiered equipment start at -1.
local parts = {engine = "bob-vehicle-engine-equipment"}
local function family(stem, last, unnumbered)
  local ids = {}
  for tier = 1, last do
    ids[tier] = "bob-vehicle-" .. stem .. "-equipment" .. (unnumbered and tier == 1 and "" or "-" .. tier)
  end
  return ids
end
for _, part in ipairs({"antenna", "chargepad", "robot"}) do parts[part] = family("roboport-" .. part, 4, true) end
parts.port = family("roboport", 4)
parts.modular = family("roboport-modular", 4)
parts.solar = family("solar-panel", 5)
parts.cell = family("fission-cell", 6)
parts.reactor = family("fission-reactor", 6)
parts.shield = family("shield", 6)
parts.battery = family("battery", 6)
parts.laser = family("laser-defense", 6)
parts.turret = family("big-turret", 4)
return parts
