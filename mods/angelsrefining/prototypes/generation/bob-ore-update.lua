if not (bobmods and bobmods.ores) then return end
if angelsmods.refining and not angelsmods.refining.disable_ore_override then return end

-- Keep the reserved index 39 and the original starting-area exceptions. A
-- product made by sorting (notably cobalt) need not have its own patch.
local ores = {
  {"bauxite", "a", 30}, {"cobalt", "b", 31}, {"gems", "c", 32}, {"gold", "d", 33},
  {"lead", "e", 34, true}, {"nickel", "f", 35}, {"quartz", "g", 36}, {"rutile", "h", 37},
  {"silver", "i", 38}, {"tin", "k", 40, true}, {"tungsten", "l", 41}, {"zinc", "m", 42}, {"thorium", "n", 43},
}
for _, entry in ipairs(ores) do
  local ore = bobmods.ores[entry[1]]
  local prototype = ore and ore.enabled and data.raw.resource[ore.name]
  if prototype and (ore.autoplace ~= "control-only" or prototype.autoplace) then
    angelsmods.functions.add_resource("update", {
      name = ore.name, order = "b-c" .. entry[2],
      autoplace = {
        starting_area = entry[4] == true, resource_index = entry[3], base_density = 8,
        regular_rq_factor_multiplier = 1, starting_rq_factor_multiplier = 1.1,
      },
    })
  end
end
