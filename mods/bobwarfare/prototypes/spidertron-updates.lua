local raw, startup = data.raw, settings.startup
local recipes, tech = bobmods.lib.recipe, bobmods.lib.tech
local cost = require("__boblibrary__/equipment-cost")
local walking, tank, logistic = "bob-walking-vehicle", "bob-tankotron", "bob-logistic-spidertron"
local base, heavy = "spidertron", "bob-heavy-spidertron"
local spiders = raw["spider-vehicle"]
local order = "b[personal-transport]-c[spidertron]-c[spider]"
spiders[base].order = order
raw["item-with-entity-data"][base].order = order
spiders[base].resistances = {
  {type = "physical", decrease = 15, percent = 60},
  {type = "impact", decrease = 50, percent = 80},
  {type = "bob-pierce", percent = 50},
  {type = "electric", decrease = 0, percent = 70},
  {type = "explosion", decrease = 30, percent = 65},
  {type = "acid", decrease = 5, percent = 70},
  {type = "fire", decrease = 20, percent = 85},
  {type = "poison", decrease = 10, percent = 80},
  {type = "laser", decrease = 0, percent = 70},
  {type = "bob-plasma", decrease = 0, percent = 90},
}
for i = 1, 8 do
  local leg = raw["spider-leg"]["spidertron-leg-" .. i]
  if leg then leg.resistances = bobmods.warfare.leg_resistances(spiders[base].resistances) end
end

local function remove_inputs(name, inputs)
  for _, ingredient in ipairs(inputs) do recipes.remove_ingredient(name, ingredient, "item") end
end
remove_inputs(base, {"raw-fish", "radar", "processing-unit"})
cost.gate(base, walking)
if raw.technology["logistics-4"] then tech.replace_prerequisite(logistic, "logistics-3", "logistics-4") end
local advanced = "bob-advanced-logistic-science-pack"
if bobmods.tech and bobmods.tech.advanced_logistic_science and raw.technology[advanced]
    and tech.replace_science_pack(logistic, "utility-science-pack", advanced) then
  cost.remove_gate(logistic, "utility-science-pack")
  cost.gate(logistic, advanced)
end

-- The three fuel thresholds are independent of the assembly overhaul.
-- Antron, tankotron and the cargo carrier share the first power tier.
local fleet = {
  {name = "bob-antron", tier = 1, supply = 1, legs = 6, plates = 0, time = 4, structure = 100, cpu = 8, modules = 2},
  {name = tank, tier = 1, supply = 2, legs = 6, plates = 5, time = 5, structure = 120, cpu = 8, modules = 2},
  {name = base, tier = 2, legs = 8, plates = 10, time = 5, cpu = 10},
  {name = logistic, tier = 1, supply = 2, legs = 8, plates = 5, time = 5, structure = 100, cpu = 10, modules = 3},
  {name = heavy, tier = 3, supply = 3, legs = 8, plates = 20, time = 6, structure = 200, cpu = 16, modules = 4},
}
local fuel = {none = 0, default = 1, nothighest = 2, all = 3}
local threshold = fuel[startup["bobmods-warfare-spidertron-needsfuel"].value] or 0
local fission = "fission-reactor-equipment"
local supply = fission
for _, candidate in ipairs({"bob-rtg", "bob-vehicle-fission-reactor-equipment-1"}) do
  if raw.item[candidate] and raw.technology[candidate] then supply = candidate; break end
end
local function burner()
  return {
    type = "burner", fuel_categories = {"chemical"}, effectivity = 1, fuel_inventory_size = 1,
    smoke = {{name = "car-smoke", deviation = {0.25, 0.25}, frequency = 200, position = {0, -1.5},
      starting_frame = 0, starting_frame_deviation = 60}},
  }
end
local function minimum(conditions, property, value)
  for _, condition in ipairs(conditions) do
    if condition.property == property then
      condition.min = math.max(value, condition.min or value)
      return
    end
  end
  conditions[#conditions + 1] = {property = property, min = value}
end
local function power(row)
  local name = row.name
  local vehicle, burns = spiders[name], row.tier <= threshold
  if burns then
    vehicle.energy_source = burner()
    if name == base then
      remove_inputs(name, {fission})
      cost.remove_gate(name, fission)
      local nuclear = raw.technology["nuclear-power"] and tech.has_recipe_unlock("nuclear-power", "uranium-fuel-cell")
      cost.gate(name, nuclear and "nuclear-power" or "uranium-processing")
    end
  elseif name == base then
    -- Keep the quantity and other input attributes supplied by Base.
    if supply ~= fission and cost.replace(name, fission, supply, supply) then cost.remove_gate(name, fission) end
  else
    -- Both smaller derivatives inherit Antron's power technology.
    local owner = name == heavy and heavy or walking
    cost.add(name, supply, row.supply, supply, owner)
  end
  if feature_flags.space_travel and (name ~= base or burns) then
    local conditions = table.deepcopy(vehicle.surface_conditions or {})
    if name ~= base then minimum(conditions, "gravity", 1) end
    if burns then minimum(conditions, "pressure", 10) end
    vehicle.surface_conditions = conditions
  end
end
for _, row in ipairs(fleet) do power(row) end

local structure, efficiency, exoskeleton = "low-density-structure", "efficiency-module-3", "exoskeleton-equipment"
local processor = "bob-advanced-processing-unit"
cost.gate(walking, structure)
if startup["bobmods-warfare-spidertron-overhaul"].value then
  for _, part in ipairs({"leg-segment", "knee", "foot", "hip", "leg", "frame", "brain"}) do
    tech.add_recipe_unlock(walking, "bob-mech-" .. part)
  end
  tech.add_recipe_unlock(tank, "bob-mech-armor-plate")
  for _, row in ipairs(fleet) do
    local bill = {cost.item("bob-mech-leg", row.legs), cost.item("bob-mech-frame")}
    if row.plates > 0 then bill[#bill + 1] = cost.item("bob-mech-armor-plate", row.plates) end
    if recipes.add_ingredients(row.name, bill) then
      recipes.set_energy_required(row.name, row.time)
      if row.name == base then
        remove_inputs(base, {exoskeleton, structure, efficiency})
        cost.remove_gate(base, efficiency)
        cost.remove_gate(base, exoskeleton)
      end
      if row.name == base or row.name == logistic then tech.replace_prerequisite(row.name, walking, tank) end
    end
  end
  cost.add("bob-mech-foot", "bob-rubber", 1, "bob-wood-processing", walking)
  cost.replace("bob-mech-leg-segment", "pipe", "bob-titanium-pipe")
  cost.replace("bob-mech-leg-segment", "steel-plate", "bob-brass-alloy", "bob-brass-processing", walking)
  for _, joint in ipairs({"bob-mech-hip", "bob-mech-knee"}) do
    cost.replace(joint, "iron-gear-wheel", "bob-titanium-gear-wheel", "bob-titanium-processing", walking)
    cost.add(joint, "bob-titanium-bearing", joint == "bob-mech-hip" and 4 or 2)
  end
  cost.replace("bob-mech-leg", "copper-cable", "bob-insulated-cable")
  if mods.bobplates then
    local cannon, tungsten = "bob-spidertron-cannon", "bob-tungsten-processing"
    cost.replace(cannon, "steel-plate", "tungsten-plate", tungsten, tank)
    cost.replace(cannon, "iron-gear-wheel", "bob-tungsten-gear-wheel", tungsten, tank)
    cost.replace("bob-mech-armor-plate", "steel-plate", "tungsten-carbide", tungsten, tank)
    if mods.boblogistics then cost.add(cannon, "bob-tungsten-pipe", 4, tungsten, tank) end
  end
  local brain = "bob-mech-brain"
  cost.add(brain, "bob-solder", 120)
  if not cost.add(brain, processor, 20, processor, walking) then cost.add(brain, efficiency, 6, efficiency, walking) end
  if not cost.add(brain, "bob-module-case", 1, "modules", walking)
      and not cost.add(brain, "bob-aluminium-plate", 10, "bob-aluminium-processing", walking) then
    cost.add(brain, "steel-plate", 10)
  end
else
  local cpu = raw.item[processor] ~= nil
  cost.gate(walking, cpu and processor or efficiency)
  cost.gate(walking, exoskeleton)
  for _, row in ipairs(fleet) do
    if row.name == base then
      if cpu then cost.fixed(base, efficiency, processor, row.cpu) end
      cost.remove_gate(base, exoskeleton)
      cost.remove_gate(base, efficiency)
    else
      recipes.add_ingredients(row.name, {
        cost.item(cpu and processor or efficiency, cpu and row.cpu or row.modules),
        cost.item(exoskeleton, row.legs / 2), cost.item(structure, row.structure),
      })
    end
  end
end
cost.replace(logistic, "steel-chest", "bob-titanium-chest")

-- Only replace the generic armour category when the specialised grid is
-- available. Retain independent categories contributed by other equipment.
local categories = raw["equipment-category"]
if categories.spidertron and categories.vehicle then
  for _, row in ipairs(fleet) do
    if row.name ~= base and (row.name == logistic or categories["armoured-vehicle"]) then
      local grid = raw["equipment-grid"][row.name .. "-equipment-grid"]
      if grid then
        local accepted = {"spidertron", "vehicle"}
        if row.name ~= logistic then accepted[3] = "armoured-vehicle" end
        for _, name in ipairs(grid.equipment_categories or {}) do
          if name ~= "armor" and name ~= "spidertron" and name ~= "vehicle" and name ~= "armoured-vehicle" then
            accepted[#accepted + 1] = name
          end
        end
        grid.equipment_categories = accepted
      end
    end
  end
end
