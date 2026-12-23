local catalog = require("prototypes.recipe.families")
local tech = bobmods.lib.tech
local packs = {
  "automation-science-pack", "logistic-science-pack", "chemical-science-pack",
  "production-science-pack", "utility-science-pack", "space-science-pack",
}
local function unit(tier, count, time)
  local inputs = {}
  for index = 1, tier + 1 do inputs[index] = {packs[index], 1} end
  return {count = count, time = time, ingredients = inputs}
end
local function unlock(recipe) return {type = "unlock-recipe", recipe = recipe} end

-- The common research supplies the board for the next processor. Tier 5
-- is a gate, not a fourth board. Publish these before Bob's prerequisite API.
local costs = {[2] = 200, [3] = 300, [4] = 500, [5] = 1000}
local common = {"modules"}
local research = {}
for tier = 2, 5 do
  common[tier] = "bob-modules-" .. tier
  local parents = {common[tier - 1]}
  if tier == 2 then parents[#parents + 1] = "advanced-circuit" end
  if tier == 3 then parents[#parents + 1] = "processing-unit" end
  parents[#parents + 1] = packs[tier + 1]
  local board = catalog.boards[tier - 1]
  research[#research + 1] = {
    type = "technology", name = common[tier],
    localised_name = {"", {"technology-name.modules"}, " " .. tier},
    icon = "__base__/graphics/technology/module.png", icon_size = 256,
    prerequisites = parents, effects = board and {unlock(board)} or {},
    unit = unit(tier, costs[tier], 30),
  }
end
data:extend(research)
tech.remove_prerequisite("modules", "advanced-circuit")
tech.add_prerequisite("modules", "plastics")
if data.raw.technology["bob-advanced-processing-unit"] then
  tech.add_prerequisite(common[4], "bob-advanced-processing-unit")
end

local pictures = {
  speed = "blue/blue", efficiency = "green/green", productivity = "red-yellow/red-yellow",
  ["pollution-clean"] = "pine/pine", ["pollution-create"] = "brown/brown", quality = "quality/gray-red",
}
local function icon(family, tier)
  return "__bobmodules__/graphics/technology/" .. pictures[family.key] .. "_0" .. tier .. ".png"
end

-- Do not recreate the first three native tiers: their science sets, unlocks
-- (including Quality's non-recipe effects) and other mods' edits must survive.
local function adapt(family, tier, name)
  local prototype = data.raw.technology[name]
  prototype.icons, prototype.icon, prototype.icon_size = nil, icon(family, tier), 256
  prototype.upgrade = false
  if tier == 2 then tech.remove_prerequisite(name, "processing-unit") end
  if tier > 1 then tech.add_prerequisite(name, common[tier]) end
  if tier > 1 or family.key == "quality" then tech.set_science_pack_count(name, 50 * tier) end
end

local function create(family, tier, name)
  local effects = {unlock(name)}
  local processor = family.processors[tier - 1]
  if processor then effects[2] = unlock(processor) end
  local prototype = {
    type = "technology", name = name, icon = icon(family, tier), icon_size = 256,
    prerequisites = tier == 1 and {common[1]} or {family.modules[tier - 1], common[tier]},
    effects = effects, unit = unit(tier, 50 * tier, tier <= 2 and 30 or 60),
  }
  if family.native then
    local first = family.modules[1]
    prototype.localised_name = {"", {"technology-name." .. first}, " " .. tier}
    prototype.localised_description = {"technology-description." .. first}
    prototype.order = first .. "-" .. tier
  end
  return prototype
end

local additions = {}
for _, family in ipairs(catalog.families) do
  for tier, name in ipairs(family.modules) do
    if family.native and tier <= 3 then
      adapt(family, tier, name)
    else
      additions[#additions + 1] = create(family, tier, name)
    end
  end
end
data:extend(additions)
