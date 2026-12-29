-- Stable IDs and nominal pollution only. Callers must still read their own
-- live furnace, upgrade destination and art at the point of assignment.
local tiers = {}
for level, pollution in ipairs({ 1.8, 2.4, 3, 3.6 }) do
  local suffix = level == 1 and "" or "-" .. level
  local name = "alloy-mixer" .. suffix
  tiers[level] = {
    name = name, furnace = "angels-induction-furnace" .. suffix,
    technology = "remelting-alloy-mixer-" .. level, pollution = pollution,
  }
  if level > 1 then tiers[level - 1].next = name end
end
return tiers
