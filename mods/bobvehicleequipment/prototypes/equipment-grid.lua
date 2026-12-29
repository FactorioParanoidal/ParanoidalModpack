local grids = {}
local function grid(name, width, height, categories)
  grids[#grids + 1] = {
    type = "equipment-grid", name = name, width = width, height = height, equipment_categories = categories,
  }
end
local function suffix(tier) return tier == 1 and "" or "-" .. tier end

grid("bob-car", 8, 2, {"car", "vehicle"})
for tier = 1, 3 do
  grid("bob-tank" .. suffix(tier), 6, 6 + 2 * tier, {"tank", "vehicle", "armoured-vehicle"})
end
for tier = 1, 3 do
  local id, height = suffix(tier), tier + 1
  grid("bob-locomotive" .. id, 8, height, {"train", "vehicle", "locomotive"})
  grid("bob-cargo-wagon" .. id, 8, height, {"train", "vehicle", "cargo-wagon"})
  grid("bob-wagon" .. id, 8, height, {"train", "vehicle"})
end

-- The first generic armoured grid belongs to the Base artillery wagon.
-- Each Bob pair precedes the generic grid for the *next* tier.
local function armoured_wagon(tier)
  grid("bob-armoured-wagon" .. suffix(tier), 10, 2 + 2 * tier, {"train", "vehicle", "armoured-vehicle", "armoured-train"})
end
armoured_wagon(1)
for tier = 1, 2 do
  for _, kind in ipairs({"locomotive", "cargo-wagon"}) do
    grid("bob-armoured-" .. kind .. suffix(tier), 10, 4 + 2 * tier, {
      "train", "vehicle", kind, "armoured-vehicle", "armoured-train", "armoured-" .. kind,
    })
  end
  armoured_wagon(tier + 1)
end

grid("unarmed-grid", 5, 10, {"car", "unarmed-vehicle"})
grid("boat-grid", 6, 12, {"vehicle", "armoured-vehicle", "cargo-wagon"})
data:extend(grids)
