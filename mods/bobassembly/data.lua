bobmods = bobmods or {}
bobmods.assembly = bobmods.assembly or {}

local function furnace_connector(variation, x, y, shadow_x, shadow_y, shadow)
  local directions = {}
  for i = 1, 4 do
    directions[i] = {
      variation = variation, main_offset = util.by_pixel(x, y),
      shadow_offset = util.by_pixel(shadow_x, shadow_y), show_shadow = shadow,
    }
  end
  return circuit_connector_definitions.create_vector(universal_connector_template, directions)
end
circuit_connector_definitions["bob-steel-furnace"] = furnace_connector(17, 14, -6, 20.5, 0.5, true)
circuit_connector_definitions["bob-electric-furnace"] = furnace_connector(0, 7, 2, 25.5, 30, false)

require("prototypes.assembly")
require("prototypes.assembly-electronics")
require("prototypes.assembly-burner")
require("prototypes.oil-refinery")
require("prototypes.chemical-plant")
require("prototypes.electric-furnace")
require("prototypes.electrolyser")
require("prototypes.chemical-mixing-furnace")
require("prototypes.distillery")
require("prototypes.fluid-furnace")
require("prototypes.centrifuge")

if feature_flags["quality"] then
  local allow = bobmods.lib.machine.allow_quality
  local machines = data.raw["assembling-machine"]
  local function tiers(prototypes, stem, first, last)
    for tier = first, last do allow(prototypes[stem .. "-" .. tier]) end
  end
  tiers(machines, "bob-assembling-machine", 4, 6)
  tiers(machines, "bob-electronics-machine", 1, 3)
  tiers(machines, "bob-chemical-plant", 2, 4)
  tiers(data.raw.furnace, "bob-electric-furnace", 2, 3)
  tiers(machines, "bob-electrolyser", 2, 5)
  allow(machines["bob-electric-chemical-mixing-furnace"])
  allow(machines["bob-electric-chemical-mixing-furnace-2"])
end
