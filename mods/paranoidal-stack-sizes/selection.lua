-- Pure category snapshot at the historical ReStack boundary. No prototype writes.
local C = require("__paranoidal-stack-sizes__/config")
local M = {}
local snapshot, conversions
local barrel_shape = require("__zzzparanoidal__/tweaks/custom/barrel-shape")
function M.capture(raw)
    local filter = data and data.paranoidal_space_age_filter
    local function is_planet(prototype)
        return filter and filter.is_space_age and filter.is_space_age(prototype)
    end
    local function may_classify(name, planet_source)
        if not planet_source then return true end
        for kind in pairs(defines.prototypes.item) do
            local item = raw[kind] and raw[kind][name]
            if item then return is_planet(item) end
        end
        return false
    end
    assert(not snapshot, "Размеры стопок: снимок категорий уже создан")
    local data = {raw = raw}
    local RS = C.categories
local ReStack_Items = {}
local Tile_Whitelist = { ["stone-brick"] = true }
local barrels = {}
for name in pairs(C.empty_barrels) do barrels[name] = true end
conversions = {}

-- A result is a product specification, never the placing item itself.
-- Use the ordinary item fast path, then only the other item subtypes.
local function places(name, entity, alternatives)
  -- Scripted variants can be built from their common base item.
  if alternatives then
    if alternatives.item == name then return true end
    for _, choice in ipairs(alternatives) do
      if choice.item == name then return true end
    end
  end
  local item = raw.item[name]
  if item then return item.place_result == entity end
  for kind in pairs(defines.prototypes.item) do
    local group = raw[kind]
    if group and group[name] then return group[name].place_result == entity end
  end
  return false
end

-- lib (Optera), адаптировано под 2.0: recipe.normal/expensive убраны.
local function add_from_item_array(items, stack_size, category, planet_source, placed_entity, alternatives)
  for _, item in pairs(items) do
    local name = item.name or item[1]
    if name and (not item.type or item.type == "item") and may_classify(name, planet_source)
      and (not placed_entity or places(name, placed_entity, alternatives)) then
      ReStack_Items[name] = { stack_size = stack_size, type = category, reverse = placed_entity ~= nil }
    end
  end
end

local function SelectItemByEntity(ent_type, stack_size, category, reverse_check)
  category = category or ent_type
  if reverse_check == nil then reverse_check = true end
  for name, entity in pairs(data.raw[ent_type] or {}) do
    if entity.minable then
      local planet_source = is_planet(entity)
      if entity.minable.result then
        local result = entity.minable.result
        -- Salvage is not a building. Historical scalar matches keep their old
        -- precedence; only newly discovered plural matches use the no-shrink rule.
        if may_classify(result, planet_source) and (not reverse_check or places(result, name, entity.placeable_by)) then
          ReStack_Items[result] = { stack_size = stack_size, type = category }
        end
      elseif entity.minable.results then
        add_from_item_array(entity.minable.results, stack_size, category, planet_source, reverse_check and name or nil, entity.placeable_by)
      end
    end
  end
end

local function SelectItemsByRecipeResult(recipe, stack_size, category)
  local planet_source = is_planet(recipe)
  if recipe.result and may_classify(recipe.result, planet_source) then
    ReStack_Items[recipe.result] = { stack_size = stack_size, type = category }
  end
  if recipe.results then
    add_from_item_array(recipe.results, stack_size, category, planet_source)
  end
end

local function SelectItemsByRecipeInput(recipe, stack_size, category)
  if recipe.ingredients then
    add_from_item_array(recipe.ingredients, stack_size, category, is_planet(recipe))
  end
end

-- INTERMEDIATE
SelectItemByEntity("resource", RS.ores, "ore", false)
for _, recipe in pairs(data.raw.recipe) do
  local fill, container, fluid, full = barrel_shape(recipe, C.empty_barrels)
  if fill ~= nil and may_classify(full.name or full[1], is_planet(recipe)) then
    barrels[full.name or full[1]] = true
    conversions[#conversions + 1] = {recipe, fill, container, fluid, full}
  end
  local category = bobmods.lib.recipe.get_category(recipe) -- Factorio 2.1: categories[1]
  if category == "smelting" then
    SelectItemsByRecipeResult(recipe, RS.plates, "smelting")
  elseif category == "rocket-building" then
    SelectItemsByRecipeInput(recipe, RS["rocket-parts"], "rocket-part")
  end
end
for _, tech in pairs(data.raw.technology) do
  if tech.unit and tech.unit.ingredients then
    add_from_item_array(tech.unit.ingredients, RS["science-pack"], "science-pack", is_planet(tech))
  end
end
-- Factorio 2.1: ItemPrototype::fuel_category -> fuel_categories (list)
local function has_fuel_category(item, category)
  if not item.fuel_categories then return false end
  for _, c in pairs(item.fuel_categories) do
    if c == category then return true end
  end
  return false
end
for _, item in pairs(data.raw.item) do
  if has_fuel_category(item, "nuclear") then
    ReStack_Items[item.name] = { stack_size = RS["fuel-category-nuclear"], type = "fuel-category-nuclear" }
    if item.burnt_result then
      ReStack_Items[item.burnt_result] = { stack_size = RS["fuel-category-nuclear"], type = "fuel-category-nuclear" }
    end
  end
end
ReStack_Items["uranium-235"] = { stack_size = RS.uranium, type = "uranium" }
ReStack_Items["uranium-238"] = { stack_size = RS.uranium, type = "uranium" }
ReStack_Items["wood"] = { stack_size = RS.wood, type = "wood" }
ReStack_Items["solid-fuel"] = { stack_size = RS["solid-fuel"], type = "solid-fuel" }
ReStack_Items["nuclear-fuel"] = { stack_size = RS["nuclear-fuel"], type = "nuclear-fuel" }
-- Preserve prior material choices except for explicitly whitelisted tiles.
for _, item in pairs(data.raw.item) do
  if item.place_as_tile and (Tile_Whitelist[item.name] or not ReStack_Items[item.name]) then
    ReStack_Items[item.name] = { stack_size = RS.tiles, type = "tile" }
  end
end

-- LOGISTIC
for _, t in ipairs({ "transport-belt", "underground-belt", "splitter", "loader", "loader-1x1" }) do
  SelectItemByEntity(t, RS.belt, "belt")
end
SelectItemByEntity("pipe", RS.pipe, "pipe")
SelectItemByEntity("pipe-to-ground", RS.pipe, "pipe")
SelectItemByEntity("container", RS.container, "container")
SelectItemByEntity("logistic-container", RS.container, "container")
SelectItemByEntity("inserter", RS.inserter, "inserter")
SelectItemByEntity("electric-pole", RS["electric-pole"], "electric-pole")
SelectItemByEntity("roboport", RS.roboport, "roboport")
SelectItemByEntity("logistic-robot", RS.robot, "robot")
SelectItemByEntity("construction-robot", RS.robot, "robot")
for _, item in pairs(data.raw["rail-planner"] or {}) do
  ReStack_Items[item.name] = { stack_size = RS.rail, type = "rail" }
end
SelectItemByEntity("rail-signal", RS["rail-signal"], "rail-signal")
SelectItemByEntity("rail-chain-signal", RS["rail-signal"], "rail-signal")
SelectItemByEntity("train-stop", RS["train-stop"], "train-stop")
for _, t in ipairs({ "locomotive", "cargo-wagon", "fluid-wagon", "artillery-wagon" }) do
  SelectItemByEntity(t, RS["train-carriage"], "train-carriage")
end
SelectItemByEntity("car", RS.car, "car")
for _, t in ipairs({ "arithmetic-combinator", "decider-combinator", "constant-combinator" }) do
  SelectItemByEntity(t, RS.combinator, "combinator")
end
ReStack_Items["red-wire"] = { stack_size = RS.wire, type = "wire" }
ReStack_Items["green-wire"] = { stack_size = RS.wire, type = "wire" }
ReStack_Items["copper-cable"] = { stack_size = RS.wire, type = "wire" }

-- PRODUCTION
SelectItemByEntity("reactor", RS.reactor, "reactor")
SelectItemByEntity("assembling-machine", RS["crafting-machine"], "crafting-machine")
SelectItemByEntity("furnace", RS.furnace, "furnace")
SelectItemByEntity("beacon", RS.beacon, "beacon")
SelectItemByEntity("mining-drill", RS["mining-drill"], "mining-drill")
SelectItemByEntity("boiler", RS.boiler, "boiler")
SelectItemByEntity("generator", RS.generator, "generator")
for _, item in pairs(data.raw["module"] or {}) do
  ReStack_Items[item.name] = { stack_size = RS.modules, type = "module" }
end

-- MILITARY
SelectItemByEntity("wall", RS.wall, "wall")
SelectItemByEntity("gate", RS.wall, "wall")
for _, t in ipairs({ "turret", "ammo-turret", "electric-turret", "artillery-turret" }) do
  SelectItemByEntity(t, RS.turret, "turret")
end

-- In 2.1 the ammo item, not an individual delivery action, owns its category.
local ammo_sizes = {
  bullet = RS["ammo-bullet"], ["shotgun-shell"] = RS["ammo-shotgun"],
  flamethrower = RS["ammo-flamethrower"], rocket = RS["ammo-rocket"],
  ["cannon-shell"] = RS["ammo-cannon"], ["artillery-shell"] = RS["ammo-artillery"],
}
for name, ammo in pairs(raw.ammo or {}) do
  local size = ammo_sizes[ammo.ammo_category]
  if size then ReStack_Items[name] = {stack_size = size, type = "ammo", native_ammo = true} end
end

    -- Keep the compact launch snapshot for compatibility. Separate launches
    -- compete by maximum quantity, duplicate outputs of one payload add up.
    local products = {}
    local function count(totals, product)
        local name = product.name or product[1]
        if name and (not product.type or product.type == "item") then
            local amount = product.amount or product[2] or math.max(product.amount_min or 0, product.amount_max or 1)
            totals[name] = (totals[name] or 0) + amount
        end
    end
    for kind in pairs(defines.prototypes.item) do
        for _, item in pairs(raw[kind] or {}) do
            if item.rocket_launch_products or item.rocket_launch_product then
                local totals = {}
                if item.rocket_launch_products then
                    for _, product in pairs(item.rocket_launch_products) do count(totals, product) end
                else
                    count(totals, item.rocket_launch_product)
                end
                for name, amount in pairs(totals) do products[name] = math.max(products[name] or 0, amount) end
            end
        end
    end
    snapshot = {categories = ReStack_Items, barrels = barrels, launch_products = products}
    return snapshot
end
-- Consume once, at the adjacent capacity pass; never retain recipe objects in the snapshot.
function M.take_conversions()
    local ready = conversions
    conversions = nil
    return ready
end
function M.get()
    return assert(snapshot, "Размеры стопок: zzzparanoidal не зафиксировал границу категорий")
end
return M
