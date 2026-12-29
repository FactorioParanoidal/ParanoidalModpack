-- Each tier is one registration, in item / recipe / equipment / research
-- order. Only IDs and scalar profile values are shared between tiers.
local item = require("__boblibrary__/equipment-cost").item
local root = "__bobvehicleequipment__/graphics/"
local M = {item = item}

function M.recipe(seconds, ingredients, categories)
  return {type = "recipe", enabled = false, energy_required = seconds, ingredients = ingredients, categories = categories}
end

function M.energy(priority, capacity, limit)
  return {type = "electric", usage_priority = priority, buffer_capacity = capacity, input_flow_limit = limit}
end

function M.research(count, time, parents, ...)
  local packs = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}}
  -- The position of military science relative to chemical varies by tier.
  for i = 1, select("#", ...) do packs[i + 2] = {select(i, ...) .. "-science-pack", 1} end
  return {type = "technology", prerequisites = parents, unit = {count = count, time = time, ingredients = packs}}
end

local function sound(profile, action, volume)
  return {filename = "__base__/sound/item/" .. profile.sound .. "-inventory-" .. action .. ".ogg", volume = volume}
end

function M.register(profile, tier, recipe, equipment, research, picture)
  local name = profile.ids[tier]
  picture = picture or name:sub(5) -- strip bob- for the local art path only
  local sprite = root .. "equipment/" .. picture .. ".png"
  local inventory = {
    type = "item", name = name, place_as_equipment_result = name, subgroup = "vehicle-equipment",
    icon = profile.separate_icon and root .. "icons/" .. picture .. ".png" or sprite,
    icon_size = profile.icon_size, order = "v[vehicle-equipment]-" .. string.format(profile.order, tier),
    stack_size = 50, weight = profile.weight,
    drop_sound = sound(profile, "move", profile.move), inventory_move_sound = sound(profile, "move", profile.move),
    pick_sound = sound(profile, "pickup", profile.pick),
  }
  recipe.name, recipe.results = name, {item(name)}
  local pixels = profile.pixels or 32
  equipment.name = name
  equipment.sprite = {filename = sprite, width = profile.width * pixels, height = profile.height * pixels, priority = "medium"}
  equipment.shape = {width = profile.width, height = profile.height, type = "full"}
  equipment.categories = equipment.categories or {"vehicle", "unarmed-vehicle"}
  research.name = name
  research.icons = bobmods.lib.tech.technology_icon_constant({
    icon = root .. "technology/" .. (profile.technology or picture) .. ".png", icon_size = profile.tech_size,
  }, "__boblibrary__/graphics/constants/constant-vehicle-equipment.png", 56, 64)
  research.effects = {{type = "unlock-recipe", recipe = name}}
  data:extend({inventory, recipe, equipment, research})
end

return M
