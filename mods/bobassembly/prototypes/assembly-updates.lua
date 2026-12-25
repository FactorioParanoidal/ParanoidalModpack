local K = require("prototypes.upgrade-kit")
local raw, machines, api = data.raw, K.machines, bobmods.lib.recipe
local function machine(tier)
  return (tier < 4 and "assembling-machine-" or "bob-assembling-machine-") .. tier
end
if not mods["aai-industry"] and K.option("burner") and raw.recipe["bob-steam-assembling-machine"]
    and raw.technology["steam-power"] then
  bobmods.lib.tech.add_recipe_unlock("steam-power", "bob-steam-assembling-machine")
end

-- These two base technologies are repriced by Bob. The later Paranoidal
-- infrastructure pass owns its individual research bill and prerequisites.
local function research(name, parents, resize)
  local tech = raw.technology[name]
  if not tech or tech.research_trigger or (resize and (not tech.unit or tech.unit.count_formula)) then return end
  for _, parent in ipairs(parents) do if not raw.technology[parent] then return end end
  if resize then
    local packs = {}
    for _, pack in ipairs({"automation-science-pack", "logistic-science-pack", "chemical-science-pack"}) do
      if not bobmods.lib.item.exists("item", pack) then return end
      packs[#packs + 1] = {pack, 1}
    end
    local unit = table.deepcopy(tech.unit)
    unit.count, unit.time, unit.ingredients = 60, 30, packs
    tech.unit = unit
  end
  tech.prerequisites = parents
end
research("automation-2", {"automation", "electronics", "steel-processing", "logistic-science-pack"})
research("automation-3", {"automation-2", "advanced-circuit", "chemical-science-pack"}, true)
for i, load in ipairs({"100kW", "135kW", "210kW"}) do
  local name = machine(i)
  if raw.item[name] then bobmods.lib.item.set_subgroup(name, "bob-assembly-machine") end
  if machines[name] then machines[name].energy_usage = load end
end

K.apply(machine(2), "automation-2", {
  {5, "bob-bronze-pipe", "bob-alloy-processing"},
  raw.item["bob-steel-gear-wheel"] and {"iron-gear-wheel", "bob-steel-gear-wheel"} or {5, "iron-gear-wheel"},
  {"steel-plate", "bob-bronze-alloy", "bob-alloy-processing"},
})
local third = machine(3)
if raw.recipe[third] and api.set_ingredients(third, {
  {type = "item", name = machine(2), amount = 1},
  {type = "item", name = "steel-plate", amount = 9},
  {type = "item", name = "advanced-circuit", amount = 3},
}) then
  -- A cobalt frame wins over aluminium. Do not require aluminium unless
  -- it is used for either the frame or the five pipes.
  if raw.item["bob-cobalt-steel-gear-wheel"] then
    K.apply(third, "automation-3", {
      {5, "bob-cobalt-steel-gear-wheel", "bob-cobalt-processing"},
      {"steel-plate", "bob-cobalt-steel-alloy", "bob-cobalt-processing"},
    })
  end
  K.apply(third, "automation-3", {
    {5, "bob-aluminium-pipe", "bob-aluminium-processing"},
    {"steel-plate", "bob-aluminium-plate", "bob-aluminium-processing"},
  })
end
if machines[third] then
  machines[third].module_slots, machines[third].drawing_box_vertical_extension = 3, nil
  K.link("assembling-machine", third, machine(4))
end
K.apply(machine(4), "automation-4", {
  K.bearing("bob-titanium-bearing", "bob-titanium-processing"),
  {"iron-gear-wheel", "bob-brass-gear-wheel", "bob-brass-processing"},
  {5, "bob-brass-pipe", "bob-brass-processing"}, {"steel-plate", "bob-titanium-plate", "bob-titanium-processing"},
})
K.apply(machine(5), "automation-5", {
  K.bearing("bob-nitinol-bearing", "bob-nitinol-processing"),
  {"steel-plate", "bob-nitinol-alloy", "bob-nitinol-processing"},
  {"iron-gear-wheel", "bob-tungsten-gear-wheel", "bob-tungsten-processing"},
  {5, "bob-tungsten-pipe", "bob-tungsten-processing"}, K.processor,
})
local sixth = machine(6)
K.apply(sixth, "automation-6", {
  {"iron-plate", "tungsten-carbide", "bob-tungsten-processing"},
  {"steel-plate", "tungsten-carbide", "bob-tungsten-processing"},
  K.bearing("bob-nitinol-bearing", "bob-nitinol-processing"),
  {"iron-gear-wheel", "bob-nitinol-gear-wheel", "bob-nitinol-processing"},
  {5, "bob-copper-tungsten-pipe", "bob-tungsten-processing"},
})
-- Modules are not in data.raw.item. A missing Bob module must not consume
-- the processor slot. The vanilla alternative inherits its original amount.
local bill = raw.recipe[sixth]
if bill and K.contains(bill, "processing-unit") then
  local module = "bob-speed-module-4"
  local gate = raw.technology[module]
  local bob = mods.bobmodules and gate and not gate.hidden and gate.enabled ~= false and raw.module and raw.module[module]
  if not bob then module = "speed-module-3"; gate = raw.technology[module] end
  if gate and not gate.hidden and gate.enabled ~= false and raw.module and raw.module[module] then
    local list = api.prepare_changes(bill, bob and {
      {"remove", "processing-unit"}, {"add", {type = "item", name = module, amount = 1}},
    } or {{"replace", "processing-unit", module}})
    if list then bill.ingredients = list; K.gate("automation-6", module) end
  end
end
for tier, count in ipairs({3, 5, 6, 8, 10, 12}) do K.limit(machine(tier), count) end

local fit = settings.startup["aai-loaders-fit-assemblers"]
if not (mods["aai-loaders"] and fit and fit.value) then return end
local function fit_layers(name, scale)
  local proto = machines[name]
  local graphics = proto and proto.graphics_set
  local layers = graphics and graphics.animation and graphics.animation.layers
  if not layers then return end
  -- Some reskins share the complete graphics set, others just a layer.
  local own = table.deepcopy(graphics)
  for _, layer in pairs(own.animation.layers) do layer.scale = scale end
  if feature_flags.freezing and mods["space-age"] and own.frozen_patch then own.frozen_patch.scale = scale end
  proto.graphics_set = own
end
if not mods["aai-industry"] and K.option("burner") then
  fit_layers("bob-steam-assembling-machine", 0.58)
  fit_layers("bob-burner-assembling-machine", 0.38)
end
for tier = 1, 6 do fit_layers(machine(tier), 0.58) end
for tier = 1, 3 do fit_layers("bob-electronics-machine-" .. tier, 0.38) end
