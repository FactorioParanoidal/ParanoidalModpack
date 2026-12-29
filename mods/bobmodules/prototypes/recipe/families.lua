-- Shared IDs and costs, not prototype rows. In particular tier 1 of both
-- pollution families has a numeric suffix; the first Base tiers do not.
local catalog = {
  electronics = mods["bobelectronics"] and 10 or 4,
  families = {}, by_key = {},
  boards = {"bob-module-processor-board", "bob-module-processor-board-2", "bob-module-processor-board-3"},
  merged = {},
}
local function family(key, native, picture, lower, upper, solder, gems)
  local stem = "bob-" .. key
  local modules, processors = {}, {}
  for tier = 1, 5 do
    if native and tier <= 3 then
      modules[tier] = key .. "-module" .. (tier == 1 and "" or "-" .. tier)
    else
      modules[tier] = stem .. "-module-" .. tier
    end
  end
  for grade = 1, 3 do
    processors[grade] = stem .. "-processor" .. (grade == 1 and "" or "-" .. grade)
  end
  local entry = {
    key = key, native = native, picture = picture, modules = modules, processors = processors,
    lower = lower, upper = upper, solder = solder, gems = gems,
  }
  catalog.families[#catalog.families + 1] = entry
  catalog.by_key[key] = entry
end

family("speed", true, "blue/blue", 16, 12, {6, 7, 8}, {"ruby", "emerald", "topaz"})
family("efficiency", true, "green/green", 16, 12, {6, 7, 8}, {"ruby", "sapphire", "amethyst"})
family("productivity", true, "red-yellow/red-yellow", 20, 16, {7, 8, 11}, {"sapphire", "amethyst", "diamond"})
family("pollution-clean", false, "pine/pine", 12, 10, {4, 5, 7}, {"ruby", "sapphire", "emerald"})
family("pollution-create", false, "brown/brown", 12, 10, {4, 5, 7}, {"ruby", "sapphire", "emerald"})
if mods["quality"] then
  family("quality", true, "quality/gray-red", 20, 16, {7, 8, 11}, {"emerald", "topaz", "diamond"})
end

function catalog.icon(directory, family, tier)
  return "__bobmodules__/graphics/" .. directory .. "/" .. family.picture .. "_0" .. tier .. ".png"
end

if settings.startup["bobmods-modules-enablegodmodules"].value then
  catalog.merged = {"bob-god-module", "bob-god-module-productivity"}
  if mods["quality"] then catalog.merged[3] = "bob-god-module-quality" end
end

function catalog.item(name, amount)
  return {type = "item", name = name, amount = amount}
end
return catalog
