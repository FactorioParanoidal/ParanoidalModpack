-- One set of mode IDs for the optional Angel's Storage integration. No effect
-- on Warehousing's storehouses, Bob chests or the list of enabled mods.
local families = {
  { name = "angels-warehouse", order = "a", icon = "warehouse", sizes = { 768, 884, 1148, 1664 } },
  { name = "angels-warehouse-passive-provider", order = "b", icon = "warehouse-log-pprovider", sizes = { 418, 480, 624, 906 } },
  { name = "angels-warehouse-active-provider", order = "c", icon = "warehouse-log-aprovider", sizes = { 512, 588, 766, 1110 } },
  { name = "angels-warehouse-storage", order = "d", icon = "warehouse-log-storage", sizes = { 768, 884, 1148, 1664 } },
  { name = "angels-warehouse-requester", order = "f", icon = "warehouse-log-requester", sizes = { 418, 480, 624, 906 } },
  { name = "angels-warehouse-buffer", order = "e", icon = "warehouse-log-buffer", sizes = { 512, 588, 766, 1110 } },
}
local legacy = settings.startup["extangels-legacy-inventory-sizes"].value
for _, family in ipairs(families) do
  family.logistic = family.name ~= "angels-warehouse"
  family.type = family.logistic and "logistic-container" or "container"
  family.icon = "__angelsaddons-storage__/graphics/icons/" .. family.icon .. ".png"
  if legacy then
    family.sizes = family.logistic and { 1900, 3378, 4856, 6336 } or { 1728, 3072, 4416, 6035 }
  end
  family.names = { family.name }
  for tier = 2, 4 do family.names[tier] = family.name .. "-mk" .. tier end
end
return families
