if not settings.startup["bobmods-power-steam"].value then return end
local names = require("prototypes.steam-series").engines
local materials = require("prototypes.recipe.steam-materials")
local tiers = {
  [2] = {bearing = "steel", gear = "steel", pipe = "steel"},
  [3] = {bearing = "cobalt-steel", bearing_gate = "cobalt", gear = "cobalt-steel", gear_gate = "cobalt",
    plate = "bob-aluminium-plate", plate_gate = "aluminium", pipe = "aluminium"},
  [4] = {bearing = "titanium", gear = "brass", gear_gate = "brass", plate = "bob-titanium-plate", plate_gate = "titanium", pipe = "brass"},
  [5] = {bearing = "nitinol", gear = "nitinol", gear_gate = "nitinol", plate = "bob-nitinol-alloy", plate_gate = "nitinol",
    pipe = "copper-tungsten", pipe_gate = "tungsten"},
}
local function gate(metal) return metal and "bob-" .. metal .. "-processing" end
for tier = 2, #names do
  local name, spec = names[tier], tiers[tier]
  local bearing = "bob-" .. spec.bearing .. "-bearing"
  -- Replace gears after the fallback addition so both quantities move together.
  if data.raw.item[bearing] then materials.add(name, bearing, 5, gate(spec.bearing_gate))
  else materials.add(name, "iron-gear-wheel", 5) end
  materials.replace(name, "iron-gear-wheel", "bob-" .. spec.gear .. "-gear-wheel", gate(spec.gear_gate))
  if spec.plate then materials.replace(name, "steel-plate", spec.plate, gate(spec.plate_gate)) end
  materials.replace(name, "pipe", "bob-" .. spec.pipe .. "-pipe", gate(spec.pipe_gate))
end
