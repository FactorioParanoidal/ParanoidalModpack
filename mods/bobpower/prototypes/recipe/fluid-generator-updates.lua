local series = require("prototypes.fluid-series")
local materials = require("prototypes.recipe.steam-materials")
local raw = data.raw
for tier, spec in ipairs(series) do
  local name, owner = spec.name, spec.technology
  -- A missing bearing costs ten additional gears even for generator II,
  -- whose normal bill would use only five cobalt steel bearings.
  local bearing = "bob-" .. spec.metal .. "-bearing"
  if raw.item[bearing] then materials.add(name, bearing, spec.bearings or 10, spec.metal_gate, owner)
  else materials.add(name, "iron-gear-wheel", 10, nil, owner) end
  materials.replace(name, "iron-gear-wheel", "bob-" .. spec.metal .. "-gear-wheel", spec.metal_gate, owner)
  materials.replace(name, "iron-plate", spec.structural, spec.structural_gate, owner)
  if tier == 1 then
    materials.replace(name, "pipe", spec.pipe, nil, owner)
  else
    materials.replace(name, "steel-plate", spec.plate, spec.plate_gate, owner)
    materials.add(name, spec.pipe, 5, spec.pipe_gate or spec.plate_gate, owner)
  end
  if raw.item["bob-advanced-processing-unit"] then
    if tier == 1 then
      local gate = raw.technology["bob-electronics"] and "bob-electronics" or "electronics"
      materials.add(name, spec.electronics, 5, gate, owner)
    else
      materials.replace(name, series[tier - 1].electronics, spec.electronics, spec.electronics, owner)
    end
  end
end
