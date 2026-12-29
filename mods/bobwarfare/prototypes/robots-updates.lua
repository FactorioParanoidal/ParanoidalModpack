if settings.startup["bobmods-warfare-robotupdate"].value ~= true then return end

local robots = require("prototypes.combat-robots")
local items, recipes = data.raw.item, data.raw.recipe
local api, tech = bobmods.lib.recipe, bobmods.lib.tech
local function item(name, amount) return {type = "item", name = name, amount = amount or 1} end
local function add(recipe, name, amount) api.add_ingredient(recipe, item(name, amount)) end
-- A complete contiguous block needs only one private bill. If a replacement
-- mod leaves a gap or a conflicting amount, keep each independently valid row.
local function append(recipe, rows)
  local complete = recipes[recipe] and api.add_ingredients
  for _, row in ipairs(rows) do
    if not items[row.name] then complete = false; break end
  end
  if complete and api.add_ingredients(recipe, rows) ~= false then return end
  for _, row in ipairs(rows) do api.add_ingredient(recipe, row) end
end
local function choose(preferred, fallback)
  return items[preferred] and preferred or fallback
end
local function material(robot, recipe, name, fallback, gate, amount)
  if items[name] then
    add(recipe, name, amount)
    tech.add_prerequisite(robot.tech, gate)
  elseif fallback then
    add(recipe, fallback, amount)
  end
end

-- The fourth capsule and its unlock are registered by Warfare in data.lua.
for tier = 1, 3 do
  local robot = robots[tier]
  local capsule = recipes[robot.tech .. "-capsule"]
  capsule.ingredients = {item(robot.name, robot.capsule_size)}
  capsule.energy_required = 1
end
for tier = 1, 3 do tech.add_recipe_unlock(robots[tier].tech, robots[tier].name) end
if bobmods.warfare.RobotRequirePrevious == true then
  for tier = 2, 4 do add(robots[tier].name, robots[tier - 1].name) end
end

local defender, distractor, destroyer, laser = robots[1], robots[2], robots[3], robots[4]
local steel, gears, cpu = "steel-plate", "iron-gear-wheel", "processing-unit"
local advanced = "bob-advanced-processing-unit"
if bobmods.warfare.FlyingRobotFrames == true then
  local frame = "flying-robot-frame"
  add(defender.name, frame)
  tech.add_prerequisite(defender.tech, "robotics")
  for tier = 2, 4 do
    local robot = robots[tier]
    material(robot, robot.name, "bob-flying-robot-frame-" .. tier, frame, "bob-robotics-" .. tier)
  end
else
  append(defender.name, {item(steel), item(defender.circuit), item(gears, 3)})
  append(distractor.name, {item(choose("bob-aluminium-plate", steel)), item(distractor.circuit)})
  material(distractor, distractor.name, "bob-cobalt-steel-gear-wheel", gears, "bob-cobalt-processing", 3)
  material(destroyer, destroyer.name, "bob-titanium-plate", steel, "bob-titanium-processing")
  add(destroyer.name, cpu)
  tech.add_prerequisite(destroyer.tech, cpu)
  add(destroyer.name, choose("bob-titanium-gear-wheel", gears), 3)
  material(laser, laser.name, "bob-silicon-nitride", steel, "bob-ceramics")
  material(laser, laser.name, advanced, cpu, advanced)
  material(laser, laser.name, "bob-nitinol-gear-wheel", gears, "bob-nitinol-processing", 3)
end

-- Prepare the brains first. Their recipes (not a single family setting)
-- decide which components and unlocks each robot actually gets.
for tier, robot in ipairs(robots) do
  local name = robot.brain
  if recipes[name] then
    api.add_additional_category(name, "electronics")
    if items["bob-solder"] then add(name, "bob-solder", 5) end
    if tier == 4 and items[advanced] then
      api.set_ingredient(name, item(cpu))
      add(name, advanced)
      tech.add_prerequisite(robot.tech, advanced)
    end
  end
end
local function component(robot, name, fallback, gate)
  if recipes[name] then
    tech.add_recipe_unlock(robot.tech, name)
    add(robot.name, name)
  else
    add(robot.name, fallback)
    if gate then tech.add_prerequisite(robot.tech, gate) end
  end
end
for tier, robot in ipairs(robots) do
  local upgraded = tier == 4 and items[advanced]
  component(robot, robot.brain, upgraded and advanced or robot.circuit, upgraded and advanced)
  if tier == 3 then tech.add_prerequisite(robot.tech, cpu) end
end

if recipes[defender.tool] then
  append(defender.tool, {item(steel), item(choose("bob-steel-gear-wheel", gears), 5)})
end
if recipes[distractor.tool] then
  material(distractor, distractor.tool, "bob-cobalt-steel-alloy", steel, "bob-cobalt-processing")
  local rows = {item(choose("bob-cobalt-steel-gear-wheel", gears), 2), item("battery")}
  if items["bob-glass"] then rows[3] = item("bob-glass") end
  append(distractor.tool, rows)
end
if recipes[destroyer.tool] then
  material(destroyer, destroyer.tool, "bob-titanium-plate", steel, "bob-titanium-processing")
  add(destroyer.tool, choose("bob-titanium-gear-wheel", gears), 2)
  material(destroyer, destroyer.tool, "bob-battery-2", "battery", "bob-battery-2")
  material(destroyer, destroyer.tool, "bob-emerald-5", nil, "bob-gem-processing-3")
end
if recipes[laser.tool] then
  material(laser, laser.tool, "bob-silicon-nitride", steel, "bob-ceramics")
  material(laser, laser.tool, "bob-nitinol-gear-wheel", gears, "bob-nitinol-processing", 2)
  material(laser, laser.tool, "bob-battery-3", "battery", "bob-battery-3")
  if items["bob-diamond-5"] then add(laser.tool, "bob-diamond-5") end
end
for _, robot in ipairs(robots) do component(robot, robot.tool, robot.ammo, robot.ammo_tech) end
