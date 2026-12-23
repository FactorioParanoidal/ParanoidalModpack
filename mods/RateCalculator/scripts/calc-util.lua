local util = require("util")

local flib_math = require("__flib__.math")
local flib_table = require("__flib__.table")

--- @alias RateCategory
--- | "output"
--- | "input"

--- @class ResourceData
--- @field yield_weight double Sum of the relative richness of eligible tiles (1 per finite tile).
--- @field products Product[]
--- @field required_fluid Product?
--- @field mining_time double

--- @alias Timescale
--- | "per-second",
--- | "per-minute",
--- | "per-hour",
--- | "transport-belts",
--- | "inserters",

--- @class CalcUtil
local calc_util = {}

--- @param set CalculationSet
--- @param error CalculationError
function calc_util.add_error(set, error)
  set.errors[error] = true
end

--- @param set CalculationSet
--- @param category RateCategory
--- @param type string
--- @param name string
--- @param quality string
--- @param amount double
--- @param invert boolean
--- @param machine_name string?
--- @param temperature double?
--- @param minimum_temperature double?
--- @param maximum_temperature double?
function calc_util.add_rate(set, category, type, name, quality, amount, invert, machine_name, temperature,
                            minimum_temperature, maximum_temperature)
  if amount == 0 then return end
  local set_rates = set.rates
  local path = type .. "/" .. name .. "/" .. quality .. (temperature or "")
  if minimum_temperature or maximum_temperature then
    path = path .. "[" .. (minimum_temperature or "") .. "," .. (maximum_temperature or "") .. "]"
  end
  local rates = set_rates[path]
  if not rates then
    if invert then
      return -- Don't remove from rates that don't exist.
    end
    --- @type Rates
    rates = {
      type = type,
      name = name,
      quality = quality,
      temperature = temperature,
      minimum_temperature = minimum_temperature,
      maximum_temperature = maximum_temperature,
      output = { machines = 0, machine_counts = {}, rate = 0 },
      input = { machines = 0, machine_counts = {}, rate = 0 },
    }
    set_rates[path] = rates
  end
  if invert then
    amount = -amount
  end
  --- @type Rate
  local rate = rates[category]
  if machine_name then
    local counts = rate.machine_counts
    -- Don't remove a machine that doesn't exist
    if not counts[machine_name] and invert then
      goto no_rate
    end
    counts[machine_name] = (counts[machine_name] or 0) + (invert and -1 or 1)
    if counts[machine_name] == 0 then
      counts[machine_name] = nil
    end
  end
  rate.rate = math.max(rate.rate + amount, 0)
  rate.machines = rate.machines + (invert and -1 or 1)
  -- Do not round away genuine small positive outputs (e.g. a distant quality tier).
  if rate.machines == 0 then rate.rate = 0 end

  ::no_rate::
  if rates.input.machines == 0 and rates.output.machines == 0 then
    set_rates[path] = nil
  end
end

--- @param set CalculationSet
--- @param entity LuaEntity
--- @param invert boolean
--- @param emissions_per_second double
--- @return double
function calc_util.process_burner(set, entity, invert, emissions_per_second)
  local entity_prototype = entity.prototype
  local burner_prototype = entity_prototype.burner_prototype --[[@as LuaBurnerPrototype]]
  local burner = entity.burner --[[@as LuaBurner]]

  local currently_burning = burner.currently_burning
  if not currently_burning then
    local item = burner.inventory.get_contents()[1]
    if item then
      currently_burning = { name = prototypes.item[item.name], quality = prototypes.quality[item.quality] }
    end
  end
  if not currently_burning then
    calc_util.add_error(set, "no-fuel")
    return emissions_per_second
  end

  local currently_burning_prototype = currently_burning.name

  local max_energy_usage = entity_prototype.get_max_energy_usage(entity.quality) * (entity.consumption_bonus + 1)
  local energy_per_item = currently_burning_prototype.fuel_value * burner_prototype.effectivity
  if energy_per_item <= 0 then
    calc_util.add_error(set, "no-fuel")
    return emissions_per_second
  end
  local burns_per_second = max_energy_usage * 60 / energy_per_item

  calc_util.add_rate(
    set,
    "input",
    "item",
    currently_burning_prototype.name,
    currently_burning.quality.name,
    burns_per_second,
    invert,
    entity.name
  )

  local burnt_result = currently_burning_prototype.burnt_result
  if burnt_result then
    calc_util.add_rate(
      set,
      "output",
      "item",
      burnt_result.name,
      currently_burning.quality.name,
      burns_per_second,
      invert,
      entity.name
    )
  end

  local emissions = (burner_prototype.emissions_per_joule[set.pollutant] or 0)
    * 60
    * max_energy_usage
    * currently_burning_prototype.fuel_emissions_multiplier
  return emissions_per_second + emissions
end

--- @param entity LuaEntity
--- @param index uint
--- @return LuaFluidPrototype?
local function get_fluid(entity, index)
  local filter = entity.has_fluid_segment(index) and entity.get_fluid_segment_filter(index)
    or entity.get_fluid_filter(index)
  if filter then
    return filter
  end

  local fluid = entity.get_fluid(index)
  if fluid then
    return prototypes.fluid[fluid.name]
  end
end

--- @param set CalculationSet
--- @param entity LuaEntity
function calc_util.process_beacon(set, entity)
  if entity.status == defines.entity_status.no_power then
    calc_util.add_error(set, "no-power")
  end
end

local function is_fuel_box(box, energy_source)
  if not energy_source then return false end
  local input = energy_source.fluid_box
  local output = energy_source.output_fluid_box
  return (input and box.index == input.index) or (output and box.index == output.index)
end

local function boiler_fluid(entity, role)
  local energy_source = entity.prototype.fluid_energy_source_prototype
  for i = 1, entity.fluids_count do
    -- Boilers are not crafting machines: their process storages have one prototype each.
    local box = entity.get_fluid_box_prototype(i)
    if box and not is_fuel_box(box, energy_source) then
      local production_type = box.production_type
      -- Some separate-pipe boilers declare their process inlet input-output (e.g. bio-boiler).
      if production_type == role or (role == "input" and production_type == "input-output") then
        return box.filter or get_fluid(entity, i)
      end
    end
  end
end

--- @param set CalculationSet
--- @param entity LuaEntity
--- @param invert boolean
function calc_util.process_boiler(set, entity, invert)
  local entity_prototype = entity.prototype

  -- heat-fluid-inside doesn't produce or consume any fluids, only the burner matters.
  if entity_prototype.boiler_mode ~= "output-to-separate-pipe" then
    return
  end

  local input_fluid = boiler_fluid(entity, "input")
  if not input_fluid then
    calc_util.add_error(set, "no-input-fluid")
    return
  end

  local target_temperature = entity_prototype.target_temperature
  --- @cast target_temperature -?

  local low = entity_prototype.minimum_input_temperature
  local high = math.min(entity_prototype.maximum_input_temperature or target_temperature, target_temperature)
  local delta = target_temperature - (low or input_fluid.default_temperature)
  if delta <= 0 or input_fluid.heat_capacity <= 0 then return end
  local rate = entity_prototype.get_max_energy_usage(entity.quality) * 60 / (delta * input_fluid.heat_capacity)
  calc_util.add_rate(set, "input", "fluid", input_fluid.name, "normal", rate, invert, entity.name, nil, low, high)

  -- A separate unfiltered outlet carries the heated inlet fluid. Conversion depends
  -- on the heat capacity ratio, not on the default temperature of the output fluid.
  local output = boiler_fluid(entity, "output") or input_fluid
  if output.heat_capacity > 0 then
    calc_util.add_rate(set, "output", "fluid", output.name, "normal",
      rate * input_fluid.heat_capacity / output.heat_capacity, invert, entity.name, target_temperature)
  end
end

-- Expected eligible output of a bonus craft, not the exclusion on an already averaged result.
local function productive_amount(product)
  local ignored = product.ignored_by_productivity or 0
  if ignored == 0 then return util.product_amount(product) end
  local chance = product.independent_probability or 1
  local shared = product.shared_probability
  if shared then chance = chance * (shared.max - shared.min) end
  local minimum = product.amount or product.amount_min
  local maximum = product.amount or product.amount_max
  local extra = product.extra_count_fraction or 0
  if minimum == maximum then return math.max(0, minimum + extra - ignored) * chance end
  if product.type == "item" then
    local first = math.max(minimum, ignored + 1)
    local count = math.max(0, maximum - first + 1)
    -- Sum the arithmetic series of integral yields above the cutoff.
    local total = count * (first + maximum - 2 * ignored) / 2
    local extra_rolls = math.max(0, maximum - math.max(minimum, ignored) + 1)
    return (total + extra_rolls * extra) * chance / (maximum - minimum + 1)
  end
  local first = math.max(minimum, ignored)
  if first >= maximum then return 0 end
  return (first + maximum - 2 * ignored) / 2 * (maximum - first) / (maximum - minimum) * chance
end

local function product_temperature(product)
  if product.type == "fluid" then
    local fluid = prototypes.fluid[product.name]
    return product.temperature or (fluid and fluid.default_temperature)
  end
end

local function quality_distribution(quality, effect)
  local distribution = {}
  local remaining = 1
  local chance = math.max(0, math.min(1, effect * quality.next_probability))
  while quality.next and chance > 0 and remaining > 0 do
    local upgraded = remaining * chance
    distribution[#distribution + 1] = {name = quality.name, share = remaining - upgraded}
    quality, remaining = quality.next, upgraded
    chance = quality.chain_probability
  end
  distribution[#distribution + 1] = {name = quality.name, share = remaining}
  return distribution
end

local function grade_name(id)
  if type(id) == "string" then return id end
  return id and id.name
end

-- A quality roll changes the grade distribution, not total expected production.
local function add_product(set, product, amount, invert, machine, quality, quality_effect, grades)
  if product.type == "fluid" then
    calc_util.add_rate(set, "output", "fluid", product.name, "normal", amount, invert, machine, product_temperature(product))
  elseif product.type == "item" then
    local fixed = grade_name(product.quality_min)
    if fixed and fixed == grade_name(product.quality_max) then
      -- Fixed bounds determine the grade even when the recipe itself is of higher quality.
      calc_util.add_rate(set, "output", "item", product.name, fixed, amount, invert, machine)
      return grades
    elseif product.quality_min or product.quality_max or (product.quality_change or 0) ~= 0 then
      calc_util.add_error(set, "quality-override")
    elseif quality_effect > 0 and product.affected_by_quality ~= false and (grades or quality.next) then
      grades = grades or quality_distribution(quality, quality_effect)
      for _, grade in ipairs(grades) do
        calc_util.add_rate(set, "output", "item", product.name, grade.name, amount * grade.share, invert, machine)
      end
      return grades
    end
    calc_util.add_rate(set, "output", "item", product.name, quality.name, amount, invert, machine)
  end
  return grades
end

--- @param set CalculationSet
--- @param entity LuaEntity
--- @param invert boolean
--- @return double
function calc_util.process_crafter(set, entity, invert, emissions_per_second)
  local recipe, quality = entity.get_recipe()
  if not recipe and entity.type == "furnace" then
    local prev = entity.previous_recipe
    if prev then
      local name = type(prev.name) == "string" and prev.name or prev.name.name
      recipe = entity.force.recipes[name]
      quality = type(prev.quality) == "string" and prototypes.quality[prev.quality] or prev.quality
    end
  end
  if not recipe then
    calc_util.add_error(set, "no-recipe")
    return emissions_per_second
  end
  quality = quality or prototypes.quality.normal

  local recipe_duration = recipe.energy / entity.crafting_speed
  local machine_name, quality_name = entity.name, quality.name
  local recipe_prototype = recipe.prototype

  for _, ingredient in pairs(recipe.ingredients) do
    local amount = ingredient.amount / recipe_duration
    calc_util.add_rate(
      set,
      "input",
      ingredient.type,
      ingredient.name,
      ingredient.type == "item" and quality_name or "normal",
      amount,
      invert,
      machine_name,
      ingredient.temperature,
      ingredient.minimum_temperature,
      ingredient.maximum_temperature
    )
  end

  local productivity = math.min(entity.productivity_bonus + recipe.productivity_bonus, recipe_prototype.maximum_productivity)
  local effects = entity.effects
  local quality_effect = effects and effects.quality or 0
  if quality_effect > 0 then
    local allowed = recipe_prototype.allowed_effects
    if allowed and allowed.quality == false then quality_effect = 0 end
  end
  local grades

  for _, product in pairs(recipe.products) do
    if product.type == "research-progress" then
      goto continue
    end

    local ordinary = util.product_amount(product)
    local bonus = productivity ~= 0 and productive_amount(product) * productivity or 0
    local amount = (ordinary + bonus) / recipe_duration
    grades = add_product(set, product, amount, invert, machine_name, quality, quality_effect, grades)

    ::continue::
  end

  return emissions_per_second * recipe_prototype.emissions_multiplier * (1 + entity.pollution_bonus)
end

--- @param set CalculationSet
--- @param entity LuaEntity
--- @param invert boolean
--- @param emissions_per_second double
--- @return double
function calc_util.process_electric_energy_source(set, entity, invert, emissions_per_second)
  local entity_prototype = entity.prototype

  -- Electric energy interfaces can have their settings adjusted at runtime, so checking the energy source is pointless.
  if entity.type == "electric-energy-interface" then
    local production = entity.power_production * 60
    if production > 0 then
      calc_util.add_rate(set, "output", "item", "rcalc-power-dummy", "normal", production, invert, entity.name)
    end
    local usage = entity.power_usage * 60
    if usage > 0 then
      calc_util.add_rate(set, "input", "item", "rcalc-power-dummy", "normal", usage, invert, entity.name)
    end
    return emissions_per_second
  end

  local electric_energy_source_prototype = entity_prototype.electric_energy_source_prototype --[[@as LuaElectricEnergySourcePrototype]]

  local added_emissions = 0
  local max_energy_usage = entity_prototype.get_max_energy_usage(entity.quality) or 0
  if max_energy_usage > 0 and max_energy_usage < flib_math.max_int53 then
    local consumption_bonus = (entity.consumption_bonus + 1)
    local drain = electric_energy_source_prototype.drain
    local amount = max_energy_usage * consumption_bonus
    if max_energy_usage ~= drain then
      amount = amount + drain
    end
    calc_util.add_rate(set, "input", "item", "rcalc-power-dummy", "normal", amount * 60, invert, entity.name)
    if entity.status == defines.entity_status.no_power then
      calc_util.add_error(set, "no-power")
    end
    added_emissions = (electric_energy_source_prototype.emissions_per_joule[set.pollutant] or 0)
      * (max_energy_usage * consumption_bonus)
      * 60
  end

  local max_energy_production = entity_prototype.get_max_energy_production(entity.quality)
  if max_energy_production > 0 and max_energy_production < flib_math.max_int53 then
    if entity.type == "solar-panel" then
      max_energy_production = max_energy_production
        * entity.surface.solar_power_multiplier
        * entity.surface.get_property("solar-power")
        / prototypes.surface_property["solar-power"].default_value
    end
    calc_util.add_rate(
      set,
      "output",
      "item",
      "rcalc-power-dummy",
      "normal",
      max_energy_production * 60,
      invert,
      entity.name
    )
  end

  return emissions_per_second + added_emissions
end

-- Storage positions are not prototype indices: process boxes can merge, and a
-- fluid energy source can have a separate spent-fluid outlet.
local function storage_for_box(entity, index)
  for i = 1, entity.fluids_count do
    local box = entity.get_fluid_box_prototype(i)
    if box then
      if box.object_name then
        if box.index == index then return i end
      else
        for _, part in ipairs(box) do
          if part.index == index then return i end
        end
      end
    end
  end
end

local function add_fluid_fuel(set, entity, invert, source, fluid, rate, outlet, temperature)
  local low, high = source.minimum_input_temperature, source.maximum_input_temperature
  if temperature then low, high = nil, nil end
  calc_util.add_rate(set, "input", "fluid", fluid.name, "normal", rate, invert, entity.name, temperature, low, high)
  local spent = outlet and (source.spent_fluid or fluid.spent_fluid)
  if spent then
    calc_util.add_rate(set, "output", "fluid", spent.name, "normal", rate * spent.amount, invert,
      entity.name, spent.temperature)
  end
end

--- @param set CalculationSet
--- @param entity LuaEntity
--- @param invert boolean
--- @param emissions_per_second double
--- @return double
function calc_util.process_fluid_energy_source(set, entity, invert, emissions_per_second)
  --- @type LuaEntityPrototype
  local entity_prototype = entity.prototype
  local source = entity_prototype.fluid_energy_source_prototype
  local index = storage_for_box(entity, source.fluid_box.index)
  local fluid = index and get_fluid(entity, index)
  if not fluid then
    calc_util.add_error(set, "no-input-fluid")
    return emissions_per_second
  end
  local power = entity_prototype.get_max_energy_usage(entity.quality) * (entity.consumption_bonus + 1) * 60
  local rate = source.fluid_usage_per_tick * 60
  local temperature
  if source.scale_fluid_usage then
    local energy = fluid.fuel_value
    if not source.burns_fluid then
      local content = entity.get_fluid(index)
      if not content then
        calc_util.add_error(set, "no-input-fluid")
        return emissions_per_second
      end
      temperature = content.temperature
      energy = (temperature - fluid.default_temperature) * fluid.heat_capacity
    end
    if energy <= 0 then
      calc_util.add_error(set, "no-fuel")
      return emissions_per_second
    end
    local demand = power / (energy * source.effectivity)
    rate = rate > 0 and math.min(rate, demand) or demand
  end
  add_fluid_fuel(set, entity, invert, source, fluid, rate, source.output_fluid_box, temperature)
  return emissions_per_second + (source.emissions_per_joule[set.pollutant] or 0) * power
end

--- @param set CalculationSet
--- @param entity LuaEntity
--- @param invert boolean
function calc_util.process_generator(set, entity, invert)
  local entity_prototype = entity.prototype
  local fluid = get_fluid(entity, 1)
  if not fluid then
    calc_util.add_error(set, "no-input-fluid")
    return
  end
  local outlet = false
  for _, box in ipairs(entity_prototype.fluidbox_prototypes) do
    if box.production_type == "output" then outlet = true; break end
  end
  local rate = entity_prototype.get_fluid_usage_per_tick(entity.quality) * 60
  local temperature
  if entity_prototype.scale_fluid_usage then
    local energy = fluid.fuel_value
    if not entity_prototype.burns_fluid then
      local content = entity.get_fluid(1)
      temperature = content and content.temperature
      energy = temperature and (temperature - fluid.default_temperature) * fluid.heat_capacity or 0
    end
    if energy > 0 and entity_prototype.effectivity > 0 then
      local watts = entity_prototype.get_max_power_output(entity.quality) * 60
      rate = math.min(rate, watts / (energy * entity_prototype.effectivity))
    end
  end
  add_fluid_fuel(set, entity, invert, entity_prototype, fluid, rate, outlet, temperature)
end

--- @param set CalculationSet
--- @param entity LuaEntity
--- @param invert boolean
function calc_util.process_heat_energy_source(set, entity, invert)
  calc_util.add_rate(
    set,
    "input",
    "item",
    "rcalc-heat-dummy",
    "normal",
    entity.prototype.get_max_energy_usage(entity.quality) * (1 + entity.consumption_bonus) * 60,
    invert,
    entity.name
  )
end

--- @param set CalculationSet
--- @param entity LuaEntity
--- @param invert boolean
function calc_util.process_lab(set, entity, invert)
  local research_data = set.research_data
  if not research_data then
    calc_util.add_error(set, "no-active-research")
    return
  end

  local prototype, lab_quality = entity.prototype, entity.quality
  local science_pack_drain = prototype.science_pack_drain_rate_percent / 100
  if prototype.uses_quality_drain_modifier then
    science_pack_drain = science_pack_drain * lab_quality.science_pack_drain_multiplier
  end
  local research_multiplier = research_data.multiplier
  local researching_speed = prototype.get_researching_speed(lab_quality)
  -- LuaEntity.speed_bonus includes the force bonus.
  local lab_multiplier = research_multiplier
    * (entity.speed_bonus + 1)
    * researching_speed
    * science_pack_drain

  -- Sample each pack independently. The current stock gives no sustainable
  -- mixing ratio, so never select an arbitrary grade by inventory order.
  local supplied = {}
  local inventory = entity.get_inventory(defines.inventory.lab_input)
  if inventory then
    for _, stack in ipairs(inventory.get_contents()) do
      local previous = supplied[stack.name]
      if previous == nil then
        supplied[stack.name] = stack.quality
      elseif previous ~= stack.quality then
        supplied[stack.name] = false
      end
    end
  end

  local inputs = flib_table.inverted(prototype.lab_inputs)
  -- Validate every pack before recording a partial lab. In 2.1 packs may be plain items.
  local capacities = {}
  for i, ingredient in ipairs(research_data.ingredients) do
    local pack = inputs[ingredient.name] and prototypes.item[ingredient.name]
    local quality = supplied[ingredient.name] or "normal"
    local capacity
    if pack then
      if pack.type == "tool" then
        capacity = pack.get_durability(quality)
      else
        capacity = pack.science_capacity * prototypes.quality[quality].science_capacity_multiplier
      end
    end
    if not capacity or capacity <= 0 then
      calc_util.add_error(set, "incompatible-science-packs")
      return
    end
    capacities[i] = capacity
  end

  for i, ingredient in ipairs(research_data.ingredients) do
    local amount = ingredient.amount * lab_multiplier / capacities[i]
    local quality = supplied[ingredient.name]
    if quality == false then calc_util.add_error(set, "mixed-science-quality") end
    calc_util.add_rate(set, "input", "item", ingredient.name, quality or "normal", amount, invert, entity.name)
  end
end

--- @param set CalculationSet
--- @param entity LuaEntity
--- @param invert boolean
function calc_util.process_mining_drill(set, entity, invert)
  local entity_prototype = entity.prototype
  local entity_productivity_bonus = entity.productivity_bonus
  local entity_speed_bonus = entity.speed_bonus

  local filter_mode = entity.mining_drill_filter_mode
  local names = {}
  if filter_mode then
    for slot = 1, entity.filter_slot_count do
      local filter = entity.get_filter(slot)
      local name = type(filter) == "string" and filter or filter and filter.name
      if name then names[name] = true end
    end
  end
  local filtered = next(names) ~= nil

  local resource_entities = entity.surface.find_entities_filtered({ area = entity.mining_area, type = "resource" })
  local resource_entities_len = #resource_entities
  if resource_entities_len == 0 then
    calc_util.add_error(set, "no-mineable-resources")
    return
  end

  --- @type table<string, ResourceData>
  local resources = {}
  local num_resource_entities = 0
  local has_input = false
  for _, box in ipairs(entity_prototype.fluidbox_prototypes) do
    if box.production_type == "input" and not is_fuel_box(box, entity_prototype.fluid_energy_source_prototype) then
      has_input = true
      break
    end
  end
  local resource_categories = entity_prototype.resource_categories or {}
  for _, resource in ipairs(resource_entities) do
    local name = resource.name
    if filtered and (filter_mode == "whitelist") ~= (names[name] == true) then goto continue end
    local proto = resource.prototype
    if not resource_categories[proto.resource_category] then goto continue end
    local mineable = proto.mineable_properties
    local required_fluid = mineable.required_fluid
    if mineable.mining_time <= 0 or (required_fluid and not has_input) then goto continue end

    local record = resources[name]
    if not record then
      record = {yield_weight = 0, products = mineable.products, mining_time = mineable.mining_time}
      if required_fluid then
        record.required_fluid = {name = required_fluid, amount = mineable.fluid_amount / 10}
      end
      resources[name] = record
    end
    local richness = proto.infinite_resource and resource.amount / proto.normal_resource_amount or 1
    record.yield_weight = record.yield_weight + richness
    num_resource_entities = num_resource_entities + 1

    ::continue::
  end

  if num_resource_entities == 0 then
    calc_util.add_error(set, "no-mineable-resources")
    return
  end

  -- Process resource entities

  local adjusted_mining_speed = entity_prototype.mining_speed * (entity_speed_bonus + 1)
  local effects = entity.effects
  local quality_effect = effects and effects.quality or 0
  local normal, grades = prototypes.quality.normal, nil

  for _, resource_data in pairs(resources) do
    local resource_multiplier = (adjusted_mining_speed / resource_data.mining_time)
      * (resource_data.yield_weight / num_resource_entities)

    -- Add required fluid to inputs
    local required_fluid = resource_data.required_fluid
    if required_fluid then
      -- Productivity does not apply to ingredients
      local fluid_per_second = required_fluid.amount * resource_multiplier
      calc_util.add_rate(set, "input", "fluid", required_fluid.name, "normal", fluid_per_second, invert,
        entity.name, nil, entity_prototype.minimum_input_temperature, entity_prototype.maximum_input_temperature)
    end

    -- Iterate each product
    for _, product in pairs(resource_data.products or {}) do
      if product.type ~= "research-progress" then
        local bonus = entity_productivity_bonus ~= 0 and productive_amount(product) * entity_productivity_bonus or 0
        local amount = (util.product_amount(product) + bonus) * resource_multiplier
        grades = add_product(set, product, amount, invert, entity.name, normal, quality_effect, grades)
      end
    end
  end
end

--- @param set CalculationSet
--- @param entity LuaEntity
--- @param invert boolean
function calc_util.process_offshore_pump(set, entity, invert)
  local fluid
  for _, box in ipairs(entity.prototype.fluidbox_prototypes) do
    if box.production_type == "output" and box.filter then
      fluid = box.filter
      break
    end
  end
  if not fluid then
    local stored = entity.get_fluid(1)
    fluid = stored and prototypes.fluid[stored.name]
  end
  if not fluid then return end

  local pumping_speed = entity.prototype.get_pumping_speed(entity.quality)
  calc_util.add_rate(set, "output", "fluid", fluid.name, "normal", pumping_speed * 60, invert,
    entity.name, fluid.default_temperature)
end

--- @param set CalculationSet
--- @param entity LuaEntity
--- @param invert boolean
function calc_util.process_reactor(set, entity, invert)
  calc_util.add_rate(
    set,
    "output",
    "item",
    "rcalc-heat-dummy",
    "normal",
    entity.prototype.get_max_energy_usage(entity.quality)
      * (1 + entity.neighbour_bonus)
      * (1 + entity.consumption_bonus)
      * 60,
    invert,
    entity.name
  )
end

return calc_util
