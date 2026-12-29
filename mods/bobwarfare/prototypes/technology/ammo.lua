local family = require("prototypes.technology.ammo-series")
local icons = "__bobwarfare__/graphics/icons/"
local base = "__base__/graphics/icons/"
local chemical, military = "chemical-science-pack", "military-science-pack"
local production, utility = "production-science-pack", "utility-science-pack"

-- Each technology owns its cost, unlocks and icon layers. In particular,
-- the base rocket puts military before chemical, unlike its upgrades.
local function unit(count, time, ...)
  local packs = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}}
  for i = 1, select("#", ...) do packs[i + 2] = {select(i, ...), 1} end
  return {count = count, time = time, ingredients = packs}
end
local function standard() return unit(100, 30, chemical, military) end
local function research(name, parents, cost, ...)
  local effects = {}
  for i = 1, select("#", ...) do effects[i] = {type = "unlock-recipe", recipe = select(i, ...)} end
  return {type = "technology", name = name, prerequisites = parents, effects = effects, unit = cost}
end
local function weapon(name, icon, parents, cost, ...)
  local tech = research(name, parents, cost, ...)
  tech.icon, tech.icon_size = icons .. icon .. ".png", 32
  return tech
end
local function bullets(row, parents, cost)
  local id = row.bullet .. "-bullet"
  local recipe = "bob-" .. id
  return weapon(row[1], id .. "-magazine", parents, cost, recipe .. "-projectile", recipe, recipe .. "-magazine")
end
local function shells(row, parents, cost)
  local id = "shotgun-" .. row.shell .. "-shell"
  return weapon(row[2], id, parents, cost, "bob-" .. id)
end
local function rocket(row, parents, cost)
  return weapon(row[3], row.rocket .. "-rocket", parents, cost, row[3], row[3] .. "-warhead")
end

local basic = family.basic
local weapons = {
  weapon(basic[1], "bullet-magazine", {"bob-cordite-processing"}, unit(100, 30, military),
    "bob-bullet-casing", "bob-magazine", "bob-bullet-projectile", "bob-bullet", "bob-bullet-magazine"),
}
local rounds = {family.blue, family.orange, family.yellow, family.red, family.purple, family.green}
for _, row in ipairs(rounds) do
  weapons[#weapons + 1] = bullets(row, {basic[1], "military-3"}, standard())
end
weapons[#weapons + 1] = weapon(basic[2], "shotgun-shell", {"bob-cordite-processing"}, unit(100, 30, military),
  "bob-shotgun-shell-casing", "bob-shot", "bob-better-shotgun-shell")
for _, row in ipairs(rounds) do
  weapons[#weapons + 1] = shells(row, {basic[2], "military-3"}, standard())
end

local previous = "bob-laser-rifle"
local function battery(tier, gem, cost, gate)
  local name = "bob-laser-rifle-ammo-" .. tier
  local tech = research(name, {previous, gate}, cost, "bob-laser-rifle-battery-" .. gem)
  tech.icon, tech.icon_size = icons .. "technology/laser-rifle.png", 64
  weapons[#weapons + 1] = tech
  previous = name
end
battery(1, "ruby", unit(75, 30, military))
battery(2, "sapphire", unit(75, 30, military))
battery(3, "emerald", standard(), "military-3")
battery(4, "amethyst", standard())
battery(5, "topaz", unit(150, 30, chemical, military, production), production)
battery(6, "diamond", unit(200, 30, chemical, military, production))

weapons[#weapons + 1] = weapon(basic[3], "rocket", {"oil-processing", "rocketry", "advanced-circuit", "military-3"},
  unit(100, 30, military, chemical), "bob-rocket", "bob-rocket-body", "bob-rocket-warhead", "bob-rocket-engine")
for _, row in ipairs({family.blue, family.orange, family.yellow, family.purple, family.red, family.green}) do
  weapons[#weapons + 1] = rocket(row, {basic[3]}, standard())
end
data:extend(weapons)

local function artillery(id, parents, overlay, size, cost, background)
  local recipe = "bob-" .. id
  -- Only the atomic shell uses the singular ID for both technology and recipe.
  local name = id == "atomic-artillery-shell" and recipe or recipe .. "s"
  local tech = research(name, parents, cost or standard(), recipe)
  tech.icons = {
    {icon = base .. (background or "artillery-shell") .. ".png", icon_size = 64, scale = 1},
    {icon = overlay, icon_size = size, scale = 32 / size, shift = {-16, -16}},
  }
  return tech
end
data:extend({
  artillery("scatter-cannon-shell", {basic[2], "tank"}, base .. "shotgun-shell.png", 64, nil, "cannon-shell"),
  artillery("poison-artillery-shell", {"artillery"}, base .. "poison-capsule.png", 64),
  artillery("fire-artillery-shell", {"artillery"}, icons .. "fire-capsule.png", 32),
  artillery("explosive-artillery-shell", {"artillery"}, base .. "grenade.png", 64),
  artillery("distractor-artillery-shell", {"distractor", "artillery"}, icons .. "distractor.png", 32),
  artillery("atomic-artillery-shell", {"atomic-bomb", "artillery"}, "__base__/graphics/technology/atomic-bomb.png", 256,
    unit(5000, 45, chemical, military, production, utility)),
})

local function plasma() return unit(100, 30, chemical, military, utility) end
data:extend({
  bullets(family.plasma, {"military-4"}, plasma()),
  shells(family.plasma, {"military-4"}, plasma()),
  rocket(family.plasma, {"military-4"}, plasma()),
})
