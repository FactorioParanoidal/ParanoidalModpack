local routes = aragasmods.functions.OV
local smooth = settings.startup["remelting-smooth-integration"].value
-- Alloy, mixing research by variant, integrated remelting level, separate tier.
local alloys = {
  { "bronze", { 1, 2, 3 }, 2, 1 },
  { "brass", { 1, 2, 3 }, 2, 1 },
  { "gunmetal", { 1 }, 1, 1 },
  { "invar", { 1 }, 1, 2 },
  { "cobalt-steel", { 1 }, 1, 2 },
  { "nitinol", { 1 }, 1, 4 },
}
for _, alloy in ipairs(alloys) do routes.mixing(alloy[1], alloy[2]) end
for _, alloy in ipairs(alloys) do
  local metal, level, tier = alloy[1], alloy[3], alloy[4]
  if smooth then
    routes.integrated(metal, level)
  else
    local technology = "remelting-tier-" .. tier
    if routes.unlock(technology, "molten-" .. metal .. "-remelting") and tier == 4 then
      routes.enable_technology(technology)
    end
  end
end
