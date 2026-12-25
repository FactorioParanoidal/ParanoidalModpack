-- Both kinds of container replace Base barrels in place. Fluids added after
-- Base's pass use Bob's historical fill-<fluid>-barrel recipe ID instead.
local gas = {
  container = "bob-gas-canister",
  category = "bob-air-pump",
  subgroup = "bob-gas-bottle",
  empty_subgroup = "bob-empty-gas-bottle",
  technology = "bob-gas-canisters",
  label = "gas-canister",
  base = "gas-canister",
  top = "cylinder-top",
  bottom = "cylinder-mid",
}
local liquid = {
  container = "bob-empty-canister",
  category = "barrelling",
  subgroup = "bob-canister",
  empty_subgroup = "bob-empty-canister",
  technology = "bob-fluid-canister-processing",
  label = "canister",
  base = "empty-canister",
  top = "canister-top",
  bottom = "canister-bottom",
}

local function layer(name, tint)
  return { icon = "__boblibrary__/graphics/icons/cylinder/" .. name .. ".png", icon_size = 32, tint = table.deepcopy(tint) }
end

local function icons(spec, fluid, shift)
  local layers = { layer(spec.base), layer(spec.top, fluid.flow_color), layer(spec.bottom, fluid.base_color) }
  if not shift then return layers end
  local size = fluid.icon_size or defines.constant.default_icon_size
  if fluid.icons then
    return util.combine_icons(layers, table.deepcopy(fluid.icons), { scale = 0.5, shift = shift }, size)
  elseif fluid.icon then
    layers[#layers + 1] = { icon = fluid.icon, icon_size = size, scale = 16 / size, shift = shift }
  end
  return layers
end

local function label(prefix, spec, fluid)
  return { prefix .. spec.label, fluid.localised_name and table.deepcopy(fluid.localised_name) or { "fluid-name." .. fluid.name } }
end

local function update_item(spec, fluid, name)
  local item = data.raw.item[name]
  if not item then
    item = { type = "item", name = name, order = "b[" .. name .. "]", stack_size = 10 }
    data:extend({ item })
  end
  item.icon = nil
  item.icons = icons(spec, fluid)
  item.localised_name = label("item-name.filled-", spec, fluid)
  item.subgroup = spec.subgroup
end

-- Replace only the container; keep the quantity, statistics exclusions,
-- temperature constraints, other products and position of every entry.
local function with_container(entries, container)
  local index
  for i, entry in ipairs(entries or {}) do
    local name = entry.name or entry[1]
    if entry.type ~= "fluid" and (name == "barrel" or name == gas.container or name == liquid.container) then
      if index then return nil end -- ambiguous: do not convert only one side of the pair
      index = i
    end
  end
  if not index then return nil end
  local list = table.deepcopy(entries)
  local row = list[index]
  local original = row.name or row[1]
  row.type, row.name, row.amount = "item", container, row.amount or row[2]
  row[1], row[2] = nil, nil
  return list, row, original
end

local function fixed_amount(row)
  if not row or row.amount_min or row.amount_max or (row.independent_probability or 1) ~= 1
      or (row.probability or 1) ~= 1 or row.shared_probability or (row.extra_count_fraction or 0) ~= 0 then return end
  local amount = row.amount or row[2]
  if type(amount) == "number" and amount > 0 then return amount end
end

local function unique(rows, kind, name)
  local found
  for _, row in ipairs(rows or {}) do
    if (row.type or "item") == kind and (row.name or row[1]) == name then
      if found then return end
      found = row
    end
  end
  return found
end

-- A late fluid can have just one half of a pair, possibly filling several
-- containers per craft. The batch volume isn't a per-container capacity.
local function describe(contents, packages, spec, fluid, name, missing_other)
  local rows, tank, previous = with_container(contents, spec.container)
  if not (rows and packages) then return end
  if missing_other and (#rows ~= 2 or #packages ~= 1) then return end
  local liquid = unique(rows, "fluid", fluid.name)
  local amount, count = fixed_amount(liquid), fixed_amount(unique(packages, "item", name))
  if not amount or not count or count ~= fixed_amount(tank) then return end
  local temperature = liquid.temperature
  if not temperature and (liquid.minimum_temperature or liquid.maximum_temperature) then
    temperature = math.max(fluid.default_temperature, liquid.minimum_temperature or fluid.default_temperature)
    if liquid.maximum_temperature then temperature = math.min(temperature, liquid.maximum_temperature) end
    if liquid.minimum_temperature and temperature < liquid.minimum_temperature then return end
  end
  return {rows = rows, amount = amount, count = count, temperature = temperature, previous = previous}
end

local function new_recipe(name, filled, spec, fluid, batch, empty)
  local count, amount = batch.count, batch.amount
  local contents = {
    { type = "fluid", name = fluid.name, amount = amount, ignored_by_stats = amount, temperature = batch.temperature },
    { type = "item", name = spec.container, amount = count, ignored_by_stats = count },
  }
  local package = { { type = "item", name = filled, amount = count, ignored_by_stats = count } }
  local recipe = {
    type = "recipe",
    name = name,
    categories = { spec.category },
    energy_required = 0.2,
    order = (empty and "c[" or "b[") .. name .. "]",
    enabled = false,
    auto_recycle = false,
    allow_quality = false,
    allow_decomposition = false,
    ingredients = empty and package or contents,
    results = empty and contents or package,
  }
  if empty then recipe.unlock_results = false end
  data:extend({ recipe })
  return recipe
end

local function configure(recipe, spec, fluid, empty)
  bobmods.lib.recipe.set_main_category(recipe, spec.category)
  recipe.subgroup = empty and spec.empty_subgroup or spec.subgroup
  recipe.localised_name = label(empty and "recipe-name.empty-filled-" or "recipe-name.fill-", spec, fluid)
  recipe.icon = nil
  recipe.icons = icons(spec, fluid, empty and { 7, 8 } or { 4, -8 })
end

local function assign_unlocks(spec, names)
  local tech = bobmods.lib.tech
  local other = spec == gas and liquid or gas
  for _, former in ipairs({"fluid-handling", "bob-fluid-barrel-processing", other.technology}) do
    if data.raw.technology[former] then tech.transfer_recipe_unlocks(former, spec.technology, names) end
  end
  -- A newly generated half has no previous owner.
  tech.add_recipe_unlocks(spec.technology, names, true)
end

local function bottle(fluid, spec)
  local groups, owner = data.raw["item-subgroup"], data.raw.technology[spec.technology]
  if not fluid or not groups[spec.subgroup] or not groups[spec.empty_subgroup]
    or not owner or owner.hidden or owner.enabled == false or owner.max_level == "infinite"
    or not data.raw["recipe-category"][spec.category]
    or not data.raw.item[spec.container] then return end

  local name = fluid.name .. "-barrel"
  local recipes = data.raw.recipe
  local empty = recipes["empty-" .. name]
  local fills, batch = {}, nil
  -- Base and an earlier Bob pass can both have registered a filling route.
  -- One filled item cannot have two capacities or return two kinds of tank.
  for _, id in ipairs({name, "fill-" .. name}) do
    local fill = recipes[id]
    if fill then
      local input = describe(fill.ingredients, fill.results, spec, fluid, name, not empty)
      if not input or (batch and (input.previous ~= batch.previous
          or input.amount * batch.count ~= batch.amount * input.count)) then return end
      if not empty and batch and input.temperature ~= batch.temperature then return end
      fills[#fills + 1], batch = {recipe = fill, rows = input.rows}, batch or input
    end
  end
  local outputs = empty and describe(empty.results, empty.ingredients, spec, fluid, name, not batch)
  if empty and not outputs then return end
  if batch and outputs and (batch.previous ~= outputs.previous
      or batch.amount * outputs.count ~= outputs.amount * batch.count) then return end
  batch = batch or outputs or {amount = 50, count = 1}
  update_item(spec, fluid, name)
  if not fills[1] then
    fills[1] = {recipe = new_recipe("fill-" .. name, name, spec, fluid, batch, false)}
  end
  if empty then
    empty.results = outputs.rows
    if empty.main_product == outputs.previous then empty.main_product = spec.container end
  else
    empty = new_recipe("empty-" .. name, name, spec, fluid, batch, true)
  end
  local unlocks = {}
  for i, fill in ipairs(fills) do
    if fill.rows then fill.recipe.ingredients = fill.rows end
    configure(fill.recipe, spec, fluid, false)
    unlocks[i] = fill.recipe.name
  end
  configure(empty, spec, fluid, true)
  unlocks[#unlocks + 1] = empty.name
  assign_unlocks(spec, unlocks)
  if mods["recycler"] and recipes[name .. "-recycling"] then
    bobmods.lib.recipe.update_recycling_recipe_from_recipe(name .. "-recycling", unlocks[1], true)
  end
end

function bobmods.lib.create_gas_bottle(fluid)
  bottle(fluid, gas)
end

function bobmods.lib.create_fluid_canister(fluid)
  bottle(fluid, liquid)
end
