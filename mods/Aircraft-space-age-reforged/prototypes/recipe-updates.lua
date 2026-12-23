local aircraft = require("shared.aircraft")
local helper = require("lib.data-util")

-- Keep material selection and its research providers together. In a Bob +
-- Angel game the alloy can move to tungsten smelting; ExtendedAngels has its
-- own copper-tungsten research and overrides the original Bob recipe.
local frames = {
  gunship = {
    {old = "iron-plate", item = "bob-cobalt-steel-alloy",
      gates = {"angels-cobalt-steel-smelting-1", "bob-cobalt-processing", "cobalt-processing"}},
  },
  jet = {
    {old = "low-density-structure", carbon = "carbon-fiber", item = "bob-nitinol-alloy", part = 50,
      gates = {"angels-nitinol-smelting-1", "bob-nitinol-processing", "nitinol-processing"}},
  },
  ["flying-fortress"] = {
    {old = "steel-plate", item = "bob-copper-tungsten-alloy",
      gates = {"angels-copper-tungsten-smelting-1", "angels-tungsten-smelting-1", "tungsten-alloy-processing", "bob-tungsten-processing"}},
    {old = "steel-plate", item = "tungsten-plate",
      gates = {"angels-tungsten-smelting-1", "tungsten-processing", "bob-tungsten-processing"}},
  },
}
local gates = {}
local variants = mods["space-age"] and settings.startup["carbon-fiber-aircraft"].value and {false, true} or {false}
for _, spec in ipairs(aircraft.aircraft) do
  local frame
  for _, candidate in ipairs(frames[spec.name] or {}) do
    if data.raw.item[candidate.item] then frame = candidate; break end
  end
  for _, carbon in ipairs(variants) do
    local recipe = data.raw.recipe[aircraft.name(spec, carbon)]
    if recipe then
      if frame and helper.replace_ingredient(recipe, carbon and frame.carbon or frame.old, frame.item, frame.part) then
        local owner = spec.technology .. (carbon and "-carbon-fiber" or "")
        if data.raw.technology[owner] then gates[owner] = frame.gates end
      end
      if spec.name ~= "cargo-plane" and data.raw.recipe.rifle and data.raw.gun.rifle then
        helper.replace_ingredient(recipe, "submachine-gun", "rifle")
      end
    end
  end
end
return gates
