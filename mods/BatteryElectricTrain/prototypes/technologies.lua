local packs = require("prototypes.pack-tiers")
local technologies = {}
local function unlock(recipe)
  return {type = "unlock-recipe", recipe = recipe}
end
local function add(name, order, parents, count, time, effects, upgrade, production)
  local science = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1}}
  if production then science[#science + 1] = {"production-science-pack", 1} end
  local base = name == name_tech_bet
  technologies[#technologies + 1] = {
    type = "technology", name = name, order = order,
    icon = graphics_path .. name .. (base and ".png" or "-tech.png"), icon_size = base and 256 or 128,
    effects = effects, prerequisites = parents, upgrade = upgrade,
    unit = {count = count, time = time, ingredients = science},
  }
end

local first = packs[1]
add(first.technology, "g-j-a", {"railway", "electric-engine"}, 100, 30, {
  unlock(name_locomotive), unlock(name_chg1), unlock(first.name .. "-empty"), unlock(first.name .. "-full"),
})
add(name_tech_chg2, "g-j-c-2", {name_tech_bet, "speed-module"}, 150, 30, {unlock(name_chg2)}, true)
add(name_tech_chg3, "g-j-c-3", {name_tech_chg2, "speed-module-2"}, 200, 30, {unlock(name_chg3)}, true)
add(name_tech_chg_tertiary, "g-j-c-4", {name_tech_chg3, "electric-energy-distribution-2"}, 200, 45, {
  unlock(name_chg1t), unlock(name_chg2t), unlock(name_chg3t),
})
for level = 2, #packs do
  local pack = packs[level]
  add(pack.technology, "i-j-b-" .. level, {packs[level - 1].technology, pack.part}, 300, pack.time, {
    unlock(pack.name .. "-empty"), unlock(pack.name .. "-full"),
  }, true, pack.production)
end
if settings.startup[setting_recycling].value then
  local effects = {}
  for i, pack in ipairs(packs) do effects[i] = unlock(pack.name .. "-recycling") end
  add(name_tech_recycling, "g-j-b", {name_tech_bet}, 300, 30, effects)
end
data:extend(technologies)
