-- ID 0 uses the base capsule and icon, but has a numbered breeding recipe.
-- Never pass a row here to data:extend: these are shared descriptors, not prototypes.
local fish = {}
for i, suffix in ipairs({"a", "b", "c", "d"}) do
  local id = i - 1
  local name = "angels-alien-fish-" .. id
  fish[i] = {
    id = id, order = suffix, entity = id == 0 and "fish" or name,
    item = id == 0 and "raw-fish" or name .. "-raw", breeding = name .. "-raw",
    icon = id == 0 and "__base__/graphics/icons/fish.png"
      or "__angelsbioprocessinggraphics__/graphics/icons/alien-fish-" .. id .. ".png",
    size = id == 0 and 64 or 32,
  }
end
fish[2].feed, fish[3].feed, fish[4].feed = "angels-algae-brown", "angels-algae-green", "angels-bio-raw-meat"
-- Pressing time, raw oil, pulp, meat. The base fish has a separate meat roll.
for i, values in ipairs({{12, 200, 5, 1}, {10, 200, 1, 1}, {8, 100, 2, 1}, {6, 50, 1, 2}}) do
  local row = fish[i]
  row.time, row.oil, row.pulp, row.meat = table.unpack(values)
end
return fish
