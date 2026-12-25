local raw, api, tech = data.raw, bobmods.lib.recipe, bobmods.lib.tech
local routes = {}
local function item(name, amount) return {type = "item", name = name, amount = amount or 1} end

-- Publish the new bill, pack yield and time together. Leave other products
-- (including any returned containers) and all non-item inputs in place.
local function revise(name, remove, additions, amount, time)
  local recipe = raw.recipe[name]
  if not recipe then return end
  local outputs
  if amount then
    outputs = api.prepare_fixed_yield(recipe, name, amount)
    if not outputs then return end
  end
  local inputs = {}
  for _, row in ipairs(recipe.ingredients or {}) do
    if (row.type or "item") ~= "item" or not remove[row.name or row[1]] then
      inputs[#inputs + 1] = row
    end
  end
  for _, row in ipairs(additions) do inputs[#inputs + 1] = row end
  if not api.set_ingredients(name, inputs) then return end
  if outputs then recipe.results = outputs end
  if time then recipe.energy_required = time end
  return true
end

if raw.item["bob-glass"] then api.add_ingredient("automation-science-pack", item("bob-glass")) end
if mods["bobelectronics"] then
  api.replace_ingredient("automation-science-pack", "copper-plate", "bob-basic-circuit-board", "item")
  api.add_ingredient("logistic-science-pack", item("electronic-circuit"))
end
if not raw.item["bob-sodium-hydroxide"] or api.add_ingredient("chemical-science-pack", item("bob-sodium-hydroxide", 2)) then
  api.set_energy_required("chemical-science-pack", 14)
end

local tier = mods["bobassembly"] and "3" or "2"
local plant, quantity, duration = "chemical-plant"
if raw.item["bob-electrolyser-3"] then
  plant, quantity, duration = "bob-electrolyser-3", 5, 35
elseif raw.item["bob-chemical-plant-2"] then
  plant, quantity, duration = "bob-chemical-plant-2", 4, 28
end
if revise("production-science-pack", {["productivity-module"] = true, rail = true},
    {item("assembling-machine-" .. tier), item(plant)}, quantity, duration) then
  routes.production = {assembler = "automation-" .. tier, plant = quantity and plant or nil}
end

local advanced = "bob-advanced-logistic-science-pack"
if bobmods.tech.advanced_logistic_science then
  if raw.item["bob-brass-chest"] and api.replace_ingredient(advanced, "steel-chest", "bob-brass-chest", "item") then
    tech.add_prerequisite(advanced, "bob-brass-processing")
  end
  local overhaul = settings.startup["bobmods-logistics-inserteroverhaul"]
  if overhaul and overhaul.value then api.set_ingredient(advanced, item("fast-inserter")) end
else
  api.hide(advanced)
end

local battery = raw.item["bob-battery-2"] and "bob-battery-2" or "battery"
local additions = {
  item("electric-engine-unit", 3), item("processing-unit", 6),
  item(raw.item["bob-solar-panel-small"] and "bob-solar-panel-small" or "solar-panel"),
  item(battery, battery == "battery" and 7 or 5),
}
local gates = {battery}
for _, pair in ipairs({{"bob-silicon-nitride", "bob-ceramics"}, {"bob-titanium-bearing", "bob-titanium-processing"}}) do
  if raw.item[pair[1]] then
    additions[#additions + 1] = item(pair[1], 5)
    gates[#gates + 1] = pair[2]
  end
end
if revise("utility-science-pack", {["flying-robot-frame"] = true}, additions, 5, 35) then
  tech.add_prerequisite("utility-science-pack", "solar-energy")
  routes.utility = gates
end

if settings.startup["bobmods-burnerphase"].value then
  if raw.item["bob-glass"] then api.add_ingredient("bob-burner-lab", item("bob-glass", 5)) end
  api.add_new_ingredient("lab", item("bob-burner-lab"))
end
if mods["recycler"] then
  api.update_recycling_recipe_single("lab")
  if raw.recipe["bob-burner-lab"] then api.update_recycling_recipe_single("bob-burner-lab") end
end
return routes
