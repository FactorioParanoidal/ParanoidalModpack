-- Fluid classification (flammable / gas / toxic) and measuring of entity contents.
-- Tables are derived from prototypes only (identical on every peer): flammable = fuel value above zero
-- (the explosion energy is computed from the fuel value, so nothing else can burn).
local FO = require("scripts.registry")
local C = require("scripts.config")

local M = {}
FO.fluids = M

-- Toxic gases and vapours of the build (Angels, Bob, Clowns, petrochem): released as a poison cloud.
local TOXIC_PATTERNS = {
  "chlor", "sulfide", "ammonia", "cyan", "nitrogen-dioxide", "nitrogen-monoxide", "nitric-oxide",
  "tetroxide", "sulfur-dioxide", "fluor", "phosgene", "carbon-monoxide", "mercury", "alien-poison",
  "hydrazine",
}
local TOXIC_EXCLUDE = { "solution", "brine" }

local flammable, gas, toxic
local recipe_cache = {}

local function has_any(name, patterns)
  for _, p in ipairs(patterns) do
    if string.find(name, p, 1, true) then return true end
  end
  return false
end

local function build()
  flammable, gas, toxic = {}, {}, {}
  for name, fluid in pairs(prototypes.fluid) do
    flammable[name] = fluid.fuel_value > 0

    -- Gas if the default temperature is above the gas temperature, or by name (upstream rule)
    if fluid.default_temperature > fluid.gas_temperature then
      gas[name] = true
    else
      gas[name] = string.find(name, "gasoline", 1, true) == nil and
          (string.find(name, "-gas", 1, true) ~= nil or string.find(name, "gas-", 1, true) ~= nil)
    end

    toxic[name] = has_any(name, TOXIC_PATTERNS) and not has_any(name, TOXIC_EXCLUDE)
  end
end

function M.reset()
  flammable, gas, toxic = nil, nil, nil
  recipe_cache = {}
end

function M.flammable_types()
  if not flammable then build() end
  return flammable
end

-- A port may have no target box, and the receiving machine can change recipe in transit.
function M.fuse_fuel(entity, index)
  if not index or index < 1 or index > entity.fluids_count then return end
  if not entity.get_fluid_box_prototype(index) then return end
  local fluid = entity.get_fluid(index)
  if fluid and fluid.amount > 0 and M.flammable_types()[fluid.name] then return fluid end
end

-- A fluid wagon has no box prototype. Other native buffers (e.g. fluid turrets) are not cargo.

-- The 2.0 capacity read: LuaFluidBox::get_capacity(k) was the capacity of the box's fluid segment (a pipe of a
-- 20-pipe line: 2000), while LuaFluidBox[k] was the box's own share. 2.1 split the capacity into
-- get_fluid_capacity (the storage itself: 100) and get_fluid_segment_capacity (2000; probe
-- test-runs/_port21-probe-src/segment, both engines). The segment capacity keeps the 2.0 fill fractions, the
-- volatile threshold and the tank check; a fluid box without a segment (a machine's box) has its own capacity.
local function capacity_of(entity, k)
  if entity.has_fluid_segment(k) then return entity.get_fluid_segment_capacity(k) end
  return entity.get_fluid_capacity(k)
end

local function fill_fraction(entity, index, amount)
  local capacity = capacity_of(entity, index)
  return capacity > 0 and math.min(1, amount / capacity) or 0
end

-- A ruptured pipe is measured by its actual debit, not the segment contents after extraction.
-- For ordinary deaths visit the eligible storages in index order; ties keep the first fuel.
function M.measure(entity, spill_index, spill)
  local last = spill_index or entity.fluids_count
  if last == 0 then return nil end
  if not flammable then build() end
  local wagon = entity.type == "fluid-wagon"
  local fluids = prototypes.fluid
  local energy, amount, toxic_amount = 0, 0, 0
  local volatile = false
  local best, best_energy, best_index, best_amount, fraction = nil, 0, nil, nil, nil
  for k = spill_index or 1, last do
    local pot = spill or ((wagon or entity.get_fluid_box_prototype(k)) and entity.get_fluid(k))
    if pot and pot.amount > 0 then
      local name, a = pot.name, pot.amount
      if flammable[name] then
        local mult = C.VOLATILE[name]
        local e = fluids[name].fuel_value * a / 1000000.0 * (mult or 1)
        local fill
        if mult and not volatile then
          fill = fill_fraction(entity, k, a)
          volatile = fill > C.VOLATILE_MIN_FRACTION
        end
        energy, amount = energy + e, amount + a
        if e > best_energy then
          best, best_energy, best_index, best_amount, fraction = name, e, k, a, fill
        end
      end
      if toxic[name] then toxic_amount = toxic_amount + a end
    end
  end
  if not best and toxic_amount == 0 then return nil end
  fraction = fraction or (best and fill_fraction(entity, best_index, best_amount)) or 0
  return {
    energy = energy,
    amount = amount,
    toxic = toxic_amount,
    fluid = best,
    fraction = fraction,
    damage_type = best and gas[best] and "explosion" or "fire",
    volatile = volatile,
  }
end

---Capacity of the first fluid box as 2.0 read it (its segment's capacity; 0 without fluid boxes).
function M.capacity(entity)
  local wagon = entity.type == "fluid-wagon"
  for k = 1, entity.fluids_count do
    if wagon or entity.get_fluid_box_prototype(k) then return capacity_of(entity, k) end
  end
  return 0
end

---The name in a furnace's previous_recipe pair can also be a string RecipeID.
function M.recipe_hazards(recipe)
  local name = type(recipe) == "string" and recipe or recipe.name
  local cached = recipe_cache[name]
  if not cached then
    if type(recipe) == "string" then recipe = prototypes.recipe[name] end
    if not recipe then return false, false end
    if not flammable then build() end
    local flam, tox = false, false
    local function scan(list)
      for _, f in pairs(list or {}) do
        if f.type == "fluid" then
          if flammable[f.name] then flam = true end
          if toxic[f.name] then tox = true end
        end
      end
    end
    scan(recipe.ingredients)
    scan(recipe.products)
    cached = { flam, tox }
    recipe_cache[name] = cached
  end
  return cached[1], cached[2]
end

return M
