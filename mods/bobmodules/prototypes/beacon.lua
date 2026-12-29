local item = require("prototypes.recipe.families").item
local names = {"beacon", "bob-beacon-2", "bob-beacon-3"}
local research = {"effect-transmission", "effect-transmission-2", "effect-transmission-3"}
local move = {filename = "__base__/sound/item/mechanical-inventory-move.ogg", volume = 0.7}
local pick = {filename = "__base__/sound/item/mechanical-inventory-pickup.ogg", volume = 0.8}

local base = data.raw.beacon.beacon
data.raw.item.beacon.subgroup = "module-beacon"
data.raw.item.beacon.weight = 50000
base.fast_replaceable_group = "beacon"
base.beacon_counter = "total"

local function inventory(tier)
  local name = names[tier]
  return {
    type = "item", name = name, place_result = name, icon = "__base__/graphics/icons/beacon.png",
    subgroup = "module-beacon", order = "a[bob-beacon]-" .. tier, stack_size = 20, weight = 50000,
    drop_sound = move, inventory_move_sound = move, pick_sound = pick,
  }
end

local function machine(tier)
  -- Both tiers inherit Base directly, including any existing mining fields.
  local fields = {name = names[tier], minable = {result = names[tier]}, module_slots = 2 * tier,
    max_health = tier == 2 and 300 or 400}
  if tier == 2 then
    fields.next_upgrade = names[3]
  else
    fields.icons_positioning = {{max_icons_per_row = 3}}
  end
  return util.merge({base, fields})
end

local function recipe(tier)
  local ingredients = {
    item(names[tier - 1], 1), item("electronic-circuit", 20), item("advanced-circuit", 20),
    item("processing-unit", 20), item("steel-plate", 10),
  }
  if tier == 3 then ingredients[#ingredients + 1] = item("copper-plate", 10) end
  ingredients[#ingredients + 1] = item("copper-cable", 10)
  return {
    type = "recipe", name = names[tier], enabled = false, energy_required = 15 * tier,
    ingredients = ingredients, results = {item(names[tier], 1)},
  }
end

local function technology(tier)
  local packs = {
    {"automation-science-pack", 1}, {"logistic-science-pack", 1},
    {"chemical-science-pack", 1}, {"production-science-pack", 1},
  }
  local parents = {research[tier - 1]}
  if tier == 2 then
    parents[2], parents[3] = "processing-unit", "production-science-pack"
  else
    parents[2] = "utility-science-pack"
    packs[5] = {"utility-science-pack", 1}
  end
  return {
    type = "technology", name = research[tier], order = "i-i-" .. tier,
    icon = "__base__/graphics/technology/effect-transmission.png", icon_size = 256,
    effects = {{type = "unlock-recipe", recipe = names[tier]}}, prerequisites = parents,
    unit = {count = 100, ingredients = packs, time = 30},
  }
end

data:extend({
  inventory(2), inventory(3), machine(2), machine(3),
  recipe(2), recipe(3), technology(2), technology(3),
})
-- Assign only after both merges, so tier 3 never inherits the new link to tier 2.
base.next_upgrade = names[2]
if mods["space-age"] then
  for tier = 2, 3 do bobmods.lib.recipe.add_additional_category(names[tier], "electromagnetics") end
end
