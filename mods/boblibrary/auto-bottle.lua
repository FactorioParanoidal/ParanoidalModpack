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
  return { icon = "__boblibrary__/graphics/icons/cylinder/" .. name .. ".png", icon_size = 32, tint = tint }
end

local function icons(spec, fluid, shift)
  local layers = { layer(spec.base), layer(spec.top, fluid.flow_color), layer(spec.bottom, fluid.base_color) }
  if not shift then return layers end
  local size = fluid.icon_size or defines.constant.default_icon_size
  if fluid.icons then
    return util.combine_icons(layers, fluid.icons, { scale = 0.5, shift = shift }, size)
  elseif fluid.icon then
    layers[#layers + 1] = { icon = fluid.icon, icon_size = size, scale = 16 / size, shift = shift }
  end
  return layers
end

local function label(prefix, spec, fluid)
  return { prefix .. spec.label, fluid.localised_name or { "fluid-name." .. fluid.name } }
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
local function replace_container(entries, container)
  for i, entry in pairs(entries) do
    local name = entry.name or entry[1]
    if entry.type ~= "fluid" and (name == "barrel" or name == gas.container or name == liquid.container) then
      if name ~= container then
        local copy = table.deepcopy(entry)
        copy.type, copy.name, copy.amount = "item", container, copy.amount or copy[2]
        copy[1], copy[2] = nil, nil
        entries[i] = copy
      end
      return
    end
  end
end

local function volume(entries, name)
  if entries then
    for _, entry in pairs(entries) do
      if entry.type == "fluid" and entry.name == name and entry.amount then return entry.amount end
    end
  end
  return 50
end

local function new_recipe(name, filled, spec, fluid, amount, empty)
  local contents = {
    { type = "fluid", name = fluid.name, amount = amount, ignored_by_stats = amount },
    { type = "item", name = spec.container, amount = 1, ignored_by_stats = 1 },
  }
  local package = { { type = "item", name = filled, amount = 1, ignored_by_stats = 1 } }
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
  local tech = bobmods.lib.tech
  bobmods.lib.recipe.set_main_category(recipe, spec.category)
  recipe.subgroup = empty and spec.empty_subgroup or spec.subgroup
  recipe.localised_name = label(empty and "recipe-name.empty-filled-" or "recipe-name.fill-", spec, fluid)
  recipe.icon = nil
  recipe.icons = icons(spec, fluid, empty and { 7, 8 } or { 4, -8 })
  tech.remove_recipe_unlock("fluid-handling", recipe.name)
  tech.remove_recipe_unlock("bob-fluid-barrel-processing", recipe.name)
  tech.add_recipe_unlock(spec.technology, recipe.name)
end

local function bottle(fluid, spec)
  local groups = data.raw["item-subgroup"]
  if not fluid or not groups[spec.subgroup] or not groups[spec.empty_subgroup]
    or not data.raw["recipe-category"][spec.category] or not data.raw.item[spec.container] then return end

  local name = fluid.name .. "-barrel"
  local recipes = data.raw.recipe
  local fill = recipes[name] or recipes["fill-" .. name]
  local empty = recipes["empty-" .. name]
  update_item(spec, fluid, name)
  if fill then
    replace_container(fill.ingredients, spec.container)
  else
    fill = new_recipe("fill-" .. name, name, spec, fluid, volume(empty and empty.results, fluid.name), false)
  end
  if empty then
    replace_container(empty.results, spec.container)
  else
    empty = new_recipe("empty-" .. name, name, spec, fluid, volume(fill.ingredients, fluid.name), true)
  end
  configure(fill, spec, fluid, false)
  configure(empty, spec, fluid, true)
  -- The recycling helper uses a same-named source recipe, not the emptying one.
  if mods["quality"] and recipes[name] and recipes[name .. "-recycling"] then
    bobmods.lib.recipe.update_recycling_recipe(name)
  end
end

function bobmods.lib.create_gas_bottle(fluid)
  bottle(fluid, gas)
end

function bobmods.lib.create_fluid_canister(fluid)
  bottle(fluid, liquid)
end
