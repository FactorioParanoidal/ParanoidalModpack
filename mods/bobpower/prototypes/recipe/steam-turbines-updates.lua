if not settings.startup["bobmods-power-steam"].value then return end
local names = require("prototypes.steam-series").turbines
local materials = require("prototypes.recipe.steam-materials")
local tiers = {
  {metal = "cobalt-steel", gate = "bob-cobalt-processing", plate = "bob-aluminium-plate", plate_gate = "bob-aluminium-processing",
    old = "electronic-circuit", circuit = "advanced-circuit"},
  {metal = "titanium", gate = "bob-titanium-processing", plate = "bob-titanium-plate", pipe = "bob-titanium-pipe",
    old = "advanced-circuit", circuit = "processing-unit"},
  {metal = "nitinol", gate = "bob-nitinol-processing", plate = "bob-nitinol-alloy", pipe = "bob-copper-tungsten-pipe",
    pipe_gate = "bob-tungsten-processing", old = "processing-unit", circuit = "bob-advanced-processing-unit"},
}
for tier, spec in ipairs(tiers) do
  local name, owner = names[tier], "bob-steam-turbine-" .. tier
  local bearing = "bob-" .. spec.metal .. "-bearing"
  if data.raw.item[bearing] then
    materials.add(name, bearing, tier == 1 and 10 or 15, tier == 1 and spec.gate or nil, owner)
  elseif tier > 1 then materials.add(name, "iron-gear-wheel", 25) end
  materials.replace(name, "iron-gear-wheel", "bob-" .. spec.metal .. "-gear-wheel", spec.gate, owner)
  materials.replace(name, tier == 1 and "copper-plate" or "steel-plate", spec.plate, spec.plate_gate or spec.gate, owner)
  if spec.pipe then materials.add(name, spec.pipe, 5, spec.pipe_gate, owner) end
  if data.raw.item["bob-advanced-processing-unit"] then
    materials.replace(name, spec.old, spec.circuit, spec.circuit, owner)
  elseif tier == 3 then
    bobmods.lib.tech.add_prerequisite(owner, "processing-unit")
  end
end
