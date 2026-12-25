local api, raw = bobmods.lib.recipe, data.raw
local items = raw.item
local function add(recipe, material, amount)
  if raw.recipe[recipe] then return api.add_ingredient(recipe, {type = "item", name = material, amount = amount}) end
end
local function replace(recipes, original, material)
  if not items[material] then return end
  for _, name in ipairs(recipes) do
    if raw.recipe[name] then api.replace_ingredient(name, original, material, "item") end
  end
end

replace({"offshore-pump", "inserter", "electric-mining-drill", "lab", "radar", "repair-pack",
  "assembling-machine-1", "splitter", "small-lamp"}, "electronic-circuit", "bob-basic-circuit-board")
if raw.fluid["bob-hydrogen-chloride"] and raw.recipe["bob-ferric-chloride-solution"] then
  api.replace_ingredient("bob-ferric-chloride-solution", "water", "bob-hydrogen-chloride", "fluid")
end

local tinned = "bob-tinned-copper-cable"
replace({"bob-insulated-cable", "bob-basic-electronic-components", "bob-electronic-components",
  "bob-integrated-electronics"}, "copper-cable", tinned)
if mods.bobplates then replace({"bob-basic-electronic-components"}, "coal", "carbon") end

-- The three grades consume 2/4/6 wafers, or half as many plates. Pick one
-- provider once; the copper fallback is not an extra cost on top of silicon.
local silicon, multiplier = "copper-plate", 1
if items["bob-silicon-wafer"] then silicon, multiplier = "bob-silicon-wafer", 2
elseif items["bob-silicon-plate"] then silicon = "bob-silicon-plate" end
for grade, name in ipairs({"bob-electronic-components", "bob-integrated-electronics", "bob-processing-electronics"}) do
  add(name, silicon, grade * multiplier)
end
replace({"bob-processing-electronics"}, "copper-cable", items["bob-gilded-copper-cable"] and "bob-gilded-copper-cable" or tinned)
replace({"bob-processing-electronics"}, "plastic-bar", "bob-silicon-nitride")

local conductor = items["bob-tin-plate"] and "bob-tin-plate" or "copper-plate"
add("bob-fibreglass-board", items["bob-glass"] and "bob-glass" or "plastic-bar", 1)
add("bob-circuit-board", conductor, 1)
if items["bob-silver-plate"] then add("bob-superior-circuit-board", "bob-silver-plate", 1) end
if items["bob-gold-plate"] then
  add("bob-multi-layer-circuit-board", "bob-gold-plate", 2)
else
  -- A provider can supply silver without supplying gold. Keep both costs.
  add("bob-superior-circuit-board", conductor, 1)
  add("bob-multi-layer-circuit-board", conductor, 2)
end

if items["bob-solder"] then
  local amounts = {1, 2, 4, 6}
  for i, recipe in ipairs({"electronic-circuit", "advanced-circuit", "processing-unit", "bob-advanced-processing-unit"}) do
    add(recipe, "bob-solder", amounts[i])
  end
end
replace({"arithmetic-combinator", "decider-combinator", "constant-combinator"}, "copper-cable", "bob-insulated-cable")
if not mods["space-age"] then
  replace({"rocket-silo", "rocket-part", "cargo-landing-pad", "satellite"}, "processing-unit", "bob-advanced-processing-unit")
end
local modules = {"speed-module-3", "efficiency-module-3", "productivity-module-3"}
if mods.quality then modules[#modules + 1] = "quality-module-3" end
replace(modules, "advanced-circuit", "bob-advanced-processing-unit")
