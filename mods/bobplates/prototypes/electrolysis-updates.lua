if not settings.startup["bobmods-plates-expensive-electrolysis"].value then return end
local raw, api = data.raw, bobmods.lib.recipe
local quality = feature_flags.quality
local recipes = raw.recipe
for _, name in ipairs({"bob-hydrogen", "bob-deuterium"}) do
  if raw.fluid[name] then raw.fluid[name].fuel_value = quality and "25kJ" or "35kJ" end
end
-- Other mods can prepend a by-product. Never resize a random or split output.
local gas = recipes["bob-petroleum-gas-cracking"]
local results = api.prepare_fixed_yield(gas, "bob-hydrogen", quality and 250 or 180, "fluid")
if results then gas.results = results end
bobmods.lib.machine.set_electric_load(raw["assembling-machine"]["bob-electrolyser"], "960kW", "11kW")
local function cell(name, seconds)
  local recipe = recipes[name]
  if not recipe then return end
  recipe.allow_consumption = false
  if quality and seconds then recipe.energy_required = seconds end
end
cell("bob-water-electrolysis", 2)
cell("bob-salt-water-electrolysis")
cell("bob-deuterium", 2)
cell("bob-brine-electrolysis")
if recipes["bob-sodium-chlorate"] and recipes["bob-sodium-perchlorate"] then
  cell("bob-sodium-chlorate", 6)
  cell("bob-sodium-perchlorate", 2)
else
  cell("bob-lithium-perchlorate", 2)
end
for _, metal in ipairs({"zinc", "nickel", "aluminium", "titanium", "silicon"}) do
  local recipe = recipes["bob-" .. metal .. "-plate"]
  if recipe then recipe.energy_required = (metal == "zinc" or metal == "nickel") and 1.6 or 3.2 end
end
if not mods["space-age"] and recipes["lithium-plate"] then recipes["lithium-plate"].energy_required = 1.6 end
