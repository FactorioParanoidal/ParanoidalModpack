if settings.startup["bobmods-warfare-robotupdate"].value ~= true or bobmods.warfare.RobotParts ~= true then return end

local robots = require("prototypes.combat-robots")
local function sound(id, volume)
  return {filename = "__base__/sound/item/" .. id .. ".ogg", volume = volume}
end
local electronic_move = sound("electric-small-inventory-move", 1)
local electronic_pick = sound("electric-small-inventory-pickup", 0.7)
local tool_move = sound("inserter-inventory-move", 0.8)
local tool_pick = sound("inserter-inventory-pickup", 0.8)
local function item(name, amount) return {type = "item", name = name, amount = amount} end
local function brain_inputs(tier)
  if tier == 1 then return {item("electronic-circuit", 2)} end
  if tier == 2 then return {item("electronic-circuit", 1), item("advanced-circuit", 1)} end
  if tier == 3 then return {item("advanced-circuit", 1), item("processing-unit", 1)} end
  return {item("processing-unit", 2)}
end

local items, recipes = {}, {}
local function part(name, sprite, order, weight, move, pick, time, inputs)
  items[#items + 1] = {
    type = "item", name = name, icon = "__bobwarfare__/graphics/icons/" .. sprite .. ".png", icon_size = 32,
    subgroup = "bob-robot-parts", order = "r[" .. order .. "]", stack_size = 100, weight = weight,
    drop_sound = move, inventory_move_sound = move, pick_sound = pick,
  }
  recipes[#recipes + 1] = {
    type = "recipe", name = name, enabled = false, energy_required = time, allow_productivity = true,
    ingredients = inputs, results = {item(name, 1)},
  }
end
for tier, robot in ipairs(robots) do
  part(robot.brain, robot.brain_sprite, "robot-brain-combat-" .. tier, 5000,
    electronic_move, electronic_pick, tier * 5, brain_inputs(tier))
end
-- All tools use the same icon, but the four empty bills must be independent.
for tier, robot in ipairs(robots) do
  part(robot.tool, "robot-tool-combat", "robot-tool-combat-" .. tier, 10000, tool_move, tool_pick, tier, {})
end
data:extend(items)
data:extend(recipes)
