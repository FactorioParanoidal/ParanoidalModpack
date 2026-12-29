local R = require("prototypes.robot-series")
local item, robot = R.item, R.robot
local items, recipes, technologies = data.raw.item, data.raw.recipe, data.raw.technology
local api, tech = bobmods.lib.recipe, bobmods.lib.tech
local previous = settings.startup["bobmods-logistics-robotrequireprevious"].value

local function add(name, material, amount)
  api.add_ingredient(name, item(material, amount))
end
local function both(tier, material, amount)
  for _, kind in ipairs(R.kinds) do add(robot(kind, tier), material, amount) end
end

-- Only combine contiguous changes to the same bill. The batch API stages
-- edits privately. Missing items and conflicting quantities must still let
-- the other rows through, just like individual ingredient calls.
local function append(name, rows)
  local complete = recipes[name] and api.add_ingredients
  for _, row in ipairs(rows) do
    if not items[row.name] then complete = false; break end
  end
  if complete and api.add_ingredients(name, rows) ~= false then return end
  for _, row in ipairs(rows) do api.add_ingredient(name, row) end
end

api.remove_ingredient("passive-provider-chest", "advanced-circuit")
api.remove_ingredient("storage-chest", "advanced-circuit")
if previous == true then
  for tier = 2, 4 do
    for _, kind in ipairs(R.kinds) do add(robot(kind, tier), robot(kind, tier - 1), 1) end
  end
end

for tier = 1, 4 do
  local name = R.brain(tier)
  local recipe = recipes[name]
  if recipe then
    api.add_additional_category(name, "electronics")
    if tier == 1 and items["bob-basic-circuit-board"] then
      recipe.ingredients = { item("bob-basic-circuit-board", 2), item("electronic-circuit", 2) }
    end
    if items["bob-solder"] then add(name, "bob-solder", 5) end
    if tier == 4 and items["bob-advanced-processing-unit"] then
      api.set_ingredient(name, item("processing-unit", 2))
      add(name, "bob-advanced-processing-unit", 2)
    end
  end
end
if items["bob-module-case"] and recipes[R.brain(1)] then
  tech.add_recipe_unlock("robotics", "bob-module-case")
  tech.add_prerequisite("robotics", "plastics")
  for tier = 1, 4 do add(R.brain(tier), "bob-module-case", 1) end
end

if recipes[R.tool("construction", 1)] then
  local function pair(tier, material, construction, logistic)
    add(R.tool("construction", tier), material, construction)
    add(R.tool("logistic", tier), material, logistic)
  end
  local function wire(tier, material, count, fallback)
    if items[material] then add(R.tool("construction", tier), material, count)
    else add(R.tool("construction", tier), "copper-cable", fallback) end
  end
  local function gears(tier, material)
    if items[material] then pair(tier, material, 1, 2)
    else pair(tier, "iron-gear-wheel", tier, tier + 1) end
  end
  local function bearing(tier, material, count)
    if items[material] then add(R.tool("logistic", tier), material, count) end
  end

  pair(1, "steel-plate", 2, 1)
  add(R.tool("construction", 1), "copper-cable", 6)
  gears(1, "bob-steel-gear-wheel")
  bearing(1, "bob-steel-bearing", 1)

  if items["bob-aluminium-plate"] then pair(2, "bob-aluminium-plate", 2, 1)
  else pair(2, "steel-plate", 1, 1) end
  wire(2, "bob-tinned-copper-cable", 6, 8)
  gears(2, "bob-cobalt-steel-gear-wheel")
  -- The cobalt gear, not an independent bearing check, gates both inputs.
  if items["bob-cobalt-steel-gear-wheel"] then
    add(R.tool("logistic", 2), "bob-cobalt-steel-bearing", 2)
    tech.add_prerequisite("bob-robots-1", "bob-cobalt-processing")
  end

  if items["bob-titanium-plate"] then pair(3, "bob-titanium-plate", 2, 1)
  else pair(3, "steel-plate", 2, 2) end
  wire(3, "bob-insulated-cable", 6, 10)
  gears(3, "bob-titanium-gear-wheel")
  bearing(3, "bob-titanium-bearing", 2)

  if items["bob-nitinol-alloy"] then
    pair(4, "bob-nitinol-alloy", 2, 1)
    tech.add_prerequisite("bob-robots-3", "bob-nitinol-processing")
  else pair(4, "steel-plate", 2, 2) end
  wire(4, "bob-gilded-copper-cable", 9, 15)
  gears(4, "bob-nitinol-gear-wheel")
  bearing(4, "bob-nitinol-bearing", 1)
  if items["tungsten-carbide"] then
    add(R.tool("logistic", 4), "tungsten-carbide", 1)
    tech.add_prerequisite("bob-robots-3", "bob-tungsten-processing")
  end
end

local best_chip = items["bob-advanced-processing-unit"] and "bob-advanced-processing-unit" or "processing-unit"
local ceramic = items["bob-silicon-nitride"] and "bob-silicon-nitride" or "steel-plate"
local function chassis(tier, metal, battery, chip)
  local frame = R.frame(tier)
  if items[frame] then
    if battery and items[battery] then api.replace_ingredient(frame, "battery", battery) end
    if items[metal] then
      api.replace_ingredient(frame, "steel-plate", metal)
      if tier == 4 then tech.add_prerequisite("bob-robotics-4", "bob-nitinol-processing") end
    end
    both(tier, frame, 1)
    return
  end

  -- A frameless tier 4 uses ceramic instead of nitinol, and can fall back
  -- to battery 2. Tier 2 alone inherits the battery from a previous robot.
  local cell = battery and items[battery] and battery or "battery"
  if tier == 4 and cell == "battery" and items["bob-battery-2"] then cell = "bob-battery-2" end
  local plate = tier == 4 and ceramic or (items[metal] and metal or "steel-plate")
  for _, kind in ipairs(R.kinds) do
    local name = robot(kind, tier)
    recipes[name].energy_required = 20
    local rows = {}
    if previous == false then rows[#rows + 1] = item("electric-engine-unit", 1) end
    if previous == false or tier > 2 then rows[#rows + 1] = item(cell, 2) end
    rows[#rows + 1] = item(plate, 1)
    rows[#rows + 1] = item(chip, 3)
    append(name, rows)
  end
end
chassis(2, "bob-aluminium-plate", nil, "advanced-circuit")
chassis(3, "bob-titanium-plate", "bob-battery-2", "processing-unit")
chassis(4, "bob-nitinol-alloy", "bob-battery-3", best_chip)

if items[R.brain(1)] then
  for _, kind in ipairs(R.kinds) do
    api.set_ingredients(robot(kind, 1), { item(R.frame(1), 1), item(R.brain(1), 1), item(R.tool(kind, 1), 1) })
  end
  for tier = 2, 4 do
    for _, kind in ipairs(R.kinds) do
      append(robot(kind, tier), { item(R.brain(tier), 1), item(R.tool(kind, tier), 1) })
    end
  end
else
  api.replace_ingredient("logistic-robot", "advanced-circuit", "electronic-circuit")
  add("bob-construction-robot-2", "advanced-circuit", 1)
  both(3, "processing-unit", 1)
  both(4, best_chip, 1)
end

-- A working item/technology pair is required for either optional source.
local source = "fission-reactor-equipment"
if items["bob-rtg"] and technologies["bob-rtg"] then
  source = "bob-rtg"
elseif items["bob-vehicle-fission-cell-equipment-1"] and technologies["bob-vehicle-fission-cell-equipment-1"] then
  source = "bob-vehicle-fission-cell-equipment-1"
end
for index, kind in ipairs(R.kinds) do
  add(robot(kind, 5), source, 1)
  -- Both recipes share the same research. Keep per-call diagnostics if a
  -- provider has removed the target or the fallback technology.
  if index == 1 or not technologies["bob-robots-4"] or not technologies[source] then
    tech.add_prerequisite("bob-robots-4", source)
  end
end
if previous == true then
  for _, kind in ipairs(R.kinds) do add(robot(kind, 5), robot(kind, 4), 1) end
else
  if items[R.frame(4)] then
    both(5, R.frame(4), 1)
  else
    for _, kind in ipairs(R.kinds) do
      local name = robot(kind, 5)
      recipes[name].energy_required = 20
      append(name, { item("electric-engine-unit", 1), item(ceramic, 1), item(best_chip, 3) })
    end
  end
  both(5, items[R.brain(4)] and R.brain(4) or best_chip, 1)
  for _, kind in ipairs(R.kinds) do add(robot(kind, 5), R.tool(kind, 4), 1) end
end
