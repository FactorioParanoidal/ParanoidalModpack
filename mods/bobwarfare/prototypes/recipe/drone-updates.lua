local api, tech = bobmods.lib.recipe, bobmods.lib.tech
local items, recipes = data.raw.item, data.raw.recipe
local frames = {"bob-robot-drone-frame", "bob-robot-drone-frame-large"}
if tech.add_recipe_unlocks and data.raw.technology.robotics and recipes[frames[1]] and recipes[frames[2]] then
  tech.add_recipe_unlocks("robotics", frames)
else
  for _, name in ipairs(frames) do tech.add_recipe_unlock("robotics", name) end
end

-- Drones use the first combat brain if its item is available, even when
-- another provider supplied it without the Warfare robot recipes.
local brain = items["bob-robot-brain-combat"]
local component = brain and "bob-robot-brain-combat" or "electronic-circuit"
for _, kind in ipairs({"gun", "laser", "flamethrower", "plasma"}) do
  api.add_ingredient("bob-robot-" .. kind .. "-drone", {type = "item", name = component, amount = brain and 1 or 3})
end
if items["bob-steel-gear-wheel"] then
  for _, name in ipairs(frames) do api.replace_ingredient(name, "iron-gear-wheel", "bob-steel-gear-wheel") end
end
if items["bob-steel-bearing"] then
  for _, name in ipairs(frames) do api.add_ingredient(name, {type = "item", name = "bob-steel-bearing", amount = 10}) end
end
