-- Both Base's <fluid>-barrel and Bob's fill-<fluid>-barrel use the same
-- item ID. The emptying recipe is a separate prototype, not a reversed bill.
local styles = {
  gas = {empty = "bob-gas-canister", label = "gas-canister", owner = "bob-gas-canisters",
    sprites = {"gas-canister", "cylinder-top", "cylinder-mid"}},
  acid = {empty = "bob-empty-canister", label = "canister", owner = "bob-fluid-canister-processing",
    sprites = {"empty-canister", "canister-top", "canister-bottom"}},
  vanilla = {empty = "barrel", label = "barrel"},
}
local containers = {}
for _, spec in pairs(styles) do containers[spec.empty] = true end
local base_sprites = {
  fill = {"barrel-fill", "barrel-fill-side-mask", "barrel-fill-top-mask"},
  full = {"barrel-fill", "barrel-side-mask", "barrel-hoop-top-mask"},
  empty = {"barrel-empty", "barrel-empty-side-mask", "barrel-empty-top-mask"},
}

local function icons(fluid, spec, role)
  local layers, paths = {}, spec.sprites or base_sprites[role]
  local path = spec.sprites and "__boblibrary__/graphics/icons/cylinder/" or "__base__/graphics/icons/fluid/barreling/"
  local size = spec.sprites and 32 or 64
  local top, side = fluid.flow_color, fluid.base_color
  if not spec.sprites then top, side = side, top end
  layers[1] = {icon = path .. paths[1] .. ".png", icon_size = size}
  layers[2] = {icon = path .. paths[2] .. ".png", icon_size = size, tint = table.deepcopy(top)}
  layers[3] = {icon = path .. paths[3] .. ".png", icon_size = size, tint = table.deepcopy(side)}
  if role ~= "full" then
    local shift = role == "fill" and {4, -8} or {7, 8}
    local fluid_size = fluid.icon_size or defines.constant.default_icon_size
    if fluid.icons then
      layers = util.combine_icons(layers, table.deepcopy(fluid.icons), {scale = 0.5, shift = shift}, fluid_size)
    elseif fluid.icon then
      layers[#layers + 1] = {icon = fluid.icon, icon_size = fluid_size, scale = 16 / fluid_size, shift = shift}
    end
  end
  return layers
end

local function label(prefix, spec, fluid)
  return {prefix .. spec.label, fluid.localised_name and table.deepcopy(fluid.localised_name) or {"fluid-name." .. fluid.name}}
end

local function lookup(name)
  local recipes = data.raw.recipe
  local full = name .. "-barrel"
  local fills = {}
  for _, id in ipairs({full, "fill-" .. full}) do
    if recipes[id] then fills[#fills + 1] = recipes[id] end
  end
  return fills, recipes["empty-" .. full], data.raw.item[full]
end

local function temperature(recipe, field, fluid, exact, minimum, maximum)
  local list = recipe and recipe[field]
  local copy
  for i, original in ipairs(list or {}) do
    if original.type == "fluid" and original.name == fluid.name then
      if copy then return end -- an ambiguous second port is not a standard fill/empty pair
      copy = table.deepcopy(list)
      local row = copy[i]
      row.temperature, row.minimum_temperature, row.maximum_temperature = nil, nil, nil
      if exact then
        row.temperature = exact
      elseif field == "ingredients" then
        row.minimum_temperature, row.maximum_temperature = minimum, maximum
      else
        -- A fluid product has one temperature, never ingredient constraints.
        local value = original.temperature or fluid.default_temperature
        if minimum and value < minimum then value = minimum end
        if maximum and value > maximum then value = maximum end
        row.temperature = value
      end
    end
  end
  return copy
end

-- Only edit ordinary container pairs. Do not silently dispose of an extra
-- ingredient, change the yield of a special recipe, or lose a temperature.
local function fixed(row)
  return type(row.amount) == "number" and row.amount > 0 and not row.amount_min and not row.amount_max
    and not row.shared_probability and (row.extra_count_fraction or 0) == 0
    and (row.independent_probability or 1) == 1 and (row.probability or 1) == 1
end

local function contents(rows, fluid, empty)
  if not rows or #rows ~= 2 then return end
  local copy = table.deepcopy(rows)
  local liquid, tank
  for _, row in ipairs(copy) do
    if row.type == "fluid" and row.name == fluid and not liquid then
      liquid = row
    elseif (row.type or "item") == "item" and containers[row.name] and not tank then
      tank = row
    else
      return
    end
    if not fixed(row) then return end
    row.ignored_by_stats = row.amount
  end
  if not (liquid and tank) then return end
  local previous = tank.name
  tank.name = empty
  return copy, liquid.amount, tank.amount, previous
end

local function package(rows, full)
  local row = rows and rows[1]
  if not (row and #rows == 1 and (row.type or "item") == "item" and row.name == full and fixed(row)) then return end
  local copy = table.deepcopy(row)
  copy.ignored_by_stats = nil
  return {copy}, row.amount
end

return function(OV)
  function OV.set_temperature_barreling(name, exact, minimum, maximum)
    local fluid = data.raw.fluid[name]
    if not fluid or (not exact and minimum and maximum and maximum < minimum) then return end
    local fills, empty, full = lookup(name)
    if not (fills[1] and empty and full) then return end
    local outputs = temperature(empty, "results", fluid, exact, minimum, maximum)
    if not outputs then return end
    local inputs = {}
    for i, fill in ipairs(fills) do
      inputs[i] = temperature(fill, "ingredients", fluid, exact, minimum, maximum)
      if not inputs[i] then return end
    end
    for i, fill in ipairs(fills) do fill.ingredients = inputs[i] end
    empty.results = outputs
  end

  function OV.barrel_overrides(name, style, pending)
    local fluid, spec = data.raw.fluid[name], styles[style] or styles.vanilla
    if not fluid or not data.raw.item[spec.empty] or (spec.sprites and not mods.boblibrary) then return end
    if spec.owner then
      local owner = data.raw.technology[spec.owner]
      if not owner or owner.hidden or owner.enabled == false or owner.max_level == "infinite" then return end
    end
    local fills, empty, full = lookup(name)
    if not (fills[1] and empty and full) then return end
    local outputs, volume_out, tanks_out, previous = contents(empty.results, name, spec.empty)
    local used, used_count = package(empty.ingredients, full.name)
    if not (outputs and used) or tanks_out ~= used_count then return end
    -- Stage both spelling variants before changing their shared return recipe.
    local plans, names = {}, {}
    for i, fill in ipairs(fills) do
      local inputs, volume_in, tanks_in, original = contents(fill.ingredients, name, spec.empty)
      local made, made_count = package(fill.results, full.name)
      if not (inputs and made) or original ~= previous or tanks_in ~= made_count
          or volume_in * used_count ~= volume_out * made_count then return end
      plans[i], names[i] = {inputs, made}, fill.name
    end
    for i, fill in ipairs(fills) do
      fill.ingredients, fill.results = plans[i][1], plans[i][2]
      fill.icon, fill.icons = nil, icons(fluid, spec, "fill")
      fill.localised_name = label("recipe-name.fill-", spec, fluid)
    end
    empty.ingredients, empty.results = used, outputs
    if empty.main_product == previous then empty.main_product = spec.empty end
    empty.icon, full.icon = nil, nil
    full.icons, empty.icons = icons(fluid, spec, "full"), icons(fluid, spec, "empty")
    empty.localised_name = label("recipe-name.empty-", spec, fluid)
    full.localised_name = label("item-name.filled-", spec, fluid)
    if spec.owner then
      names[#names + 1] = empty.name
      for _, owner in ipairs({"fluid-handling", "bob-fluid-barrel-processing", styles.gas.owner, styles.acid.owner}) do
        if owner ~= spec.owner then OV.remove_unlock(owner, names) end
      end
      OV.add_unlock(spec.owner, names)
    end
    -- One reverse recipe per filled item, in the same preference order as Bob.
    if pending then pending[#pending + 1] = fills[1].name
    else angelsmods.functions.patch_recycling_recipes({fills[1].name}) end
  end
end
