if not bobmods then
  bobmods = {}
end
if not bobmods.tech then
  bobmods.tech = {}
end

bobmods.tech.advanced_logistic_science = true

require("prototypes.technology.technology")
require("prototypes.item.item")
require("prototypes.entity.entity")
require("prototypes.recipe.recipe")

require("prototypes.technology.technology-alien")
require("prototypes.item.item-alien")
require("prototypes.entity.entity-alien")
require("prototypes.recipe.recipe-alien")

-- Both Bob domes use the base lab geometry; the alien lab is optional.
for _, name in ipairs({"bob-lab-2", "bob-lab-alien"}) do
  local lab = data.raw.lab[name]
  if lab then
    lab.circuit_connector = table.deepcopy(circuit_connector_definitions["lab"])
    lab.circuit_wire_max_distance = lab_circuit_wire_max_distance
  end
end
