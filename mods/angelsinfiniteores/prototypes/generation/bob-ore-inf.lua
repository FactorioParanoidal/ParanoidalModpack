if not mods.bobores or (angelsmods.refining and not angelsmods.ores.disable_ore_override) then return end

local deposits = require("prototypes.generation.ore-pairs")
-- The regular sprite, map colour and particle come from the parent resource.
-- Keep the core IDs independent of Bob's prefix, and preserve the original
-- registration order even though Refining sorts thorium after zinc.
local catalog = {
  {"bauxite", "bauxite-ore", 3, {0.777, 0.7, 0.333}},
  {"cobalt", "cobalt-ore", 3, {0.3, 0.53, 0.77}},
  {"gems", "gem-ore", 3, {0, 1, 0}},
  {"gold", "gold-ore", 3, {1, 0.75, 0}},
  {"lead", "lead-ore", 3, {0.5, 0.5, 0.5}},
  {"nickel", "nickel-ore", 3, {0.54, 0.8, 0.75}},
  {"quartz", "quartz", 3, {1, 1, 1}},
  {"rutile", "rutile-ore", 3, {0.8, 0.55, 0.7}},
  {"silver", "silver-ore", 3, {0.875, 0.975, 1}},
  {"thorium", "thorium-ore", 2, {0.95, 0.95, 0.95}},
  {"tin", "tin-ore", 2, {0.95, 0.95, 0.95}},
  {"tungsten", "tungsten-ore", 2, {0.75, 0.5, 0.25}},
  {"zinc", "zinc-ore", 2, {0.34, 0.9, 0.81}},
}
for _, spec in ipairs(catalog) do
  local ore = bobmods.ores[spec[1]]
  local parent = ore and ore.enabled and data.raw.resource[ore.name]
  local name = "infinite-" .. spec[2]
  -- Angel sorting may enable cobalt as a product without enabling placement.
  if parent and (ore.autoplace ~= "control-only" or parent.autoplace) and not data.raw.resource[name] then
    local color = spec[4]
    deposits.make({
      name = name, get = ore.name, output_name = ore.name, sheet = spec[3],
      map_color = table.deepcopy(parent.map_color), tint = {r = color[1], g = color[2], b = color[3]},
      mining_time = 1, acid_to_mine = "sulfuric-acid",
    }, 5, spec[1] == "bauxite" and ore.name or nil)
  end
end
