local aircraft = require("shared.aircraft")
local helper = require("lib.data-util")

local frame_gates = require("prototypes.recipe-updates")
for _, spec in ipairs(aircraft.aircraft) do
  local technology = spec.technology
  local candidates = frame_gates[technology]
  if candidates then helper.material_gate(technology, candidates) end
  -- A carbon-only substitution has no corresponding gate to inherit.
  local carbon = technology .. "-carbon-fiber"
  if frame_gates[carbon] and frame_gates[carbon] ~= candidates then
    helper.material_gate(carbon, frame_gates[carbon])
  end
end

-- Alternative Oil can remove Flammables; never overwrite this decision in the non-combat branch.
if data.raw.technology.hydrocarbons then helper.remove_prerequisite("napalm", "flammables") end

if mods["space-age"] then
  local fortress = data.raw.technology["flying-fortress"]
  local flight = helper.unit(fortress)
  if flight then
    helper.science(flight, "metallurgic-science-pack")
    helper.prerequisite(fortress.name, "metallurgic-science-pack")
    fortress.unit = flight
  end
  local shield = data.raw.technology["aircraft-energy-shield"]
  local protection = helper.unit(shield)
  if protection then
    protection.count, protection.count_formula = 1000, nil
    helper.science(protection, "space-science-pack")
    helper.science(protection, "electromagnetic-science-pack")
    helper.prerequisite(shield.name, "electromagnetic-science-pack")
    shield.unit = protection
  end
  local afterburner = data.raw.technology.afterburner
  local boost = helper.unit(afterburner)
  if boost then
    boost.ingredients = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1}, {"space-science-pack", 1}}
    helper.remove_prerequisite("afterburner", "utility-science-pack")
    helper.prerequisite("afterburner", "space-science-pack")
    afterburner.unit = boost
  end
  if settings.startup["aircraft-change-vanilla-tech-tree"].value then
    helper.prerequisite("rocket-silo", "cargo-planes")
    helper.prerequisite("space-platform-thruster", "afterburner")
  end
end

local non_combat = settings.startup["non-combat-mode"].value
if non_combat then
  -- A shield can still be fitted to an existing plane or another aircraft
  -- grid. Keep the gunship's material and flight gates, not the disabled hull.
  local shield = data.raw.technology["aircraft-energy-shield"]
  for _, parent in ipairs(shield.prerequisites or {}) do
    if parent == "gunships" then
      helper.remove_prerequisite(shield.name, parent)
      for _, gate in ipairs(data.raw.technology.gunships.prerequisites or {}) do
        if gate ~= shield.name and gate ~= parent then helper.prerequisite(shield.name, gate) end
      end
      break
    end
  end
end

for _, spec in ipairs(aircraft.aircraft) do
  local carbon = data.raw.technology[spec.technology .. "-carbon-fiber"]
  if carbon and mods["space-age"] and settings.startup["carbon-fiber-aircraft"].value then
    helper.carbon_cost(data.raw.technology[spec.technology], carbon)
  end
  if non_combat and spec.name ~= "cargo-plane" then
    data.raw.technology[spec.technology].enabled = false
    if carbon then carbon.enabled = false end
  end
end
