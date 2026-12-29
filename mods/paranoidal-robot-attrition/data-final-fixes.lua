-- Runs after zzzparanoidal (optional dependency): wrecks copy the final robot icons, repair recipes follow the final
-- robot unlocks, and the build's recipe-icon sync and recycling rebuild never see the repair recipes.
local shared = require("shared")
local util = require("util")

local robot_icon = "__base__/graphics/icons/logistic-robot.png"
local destroyed_icon = "__core__/graphics/icons/alerts/destroyed-icon.png"

---------------------------------------------------------------------------------------------------
-- Explosions: the look and sound of vanilla explosions (taken here, after sound mods changed them) with area
-- damage instead of their stone particles; the robot's own death adds the metal debris. Rings add up.

local function explosion(name, base_names, rings)
  local base
  for _, base_name in ipairs(base_names) do
    base = base or data.raw.explosion[base_name]
  end
  local prototype = table.deepcopy(base)
  prototype.name = name
  prototype.localised_name = {"entity-name." .. name}
  prototype.hidden = true
  local effects = {}
  for _, ring in ipairs(rings) do
    effects[#effects + 1] = {
      type = "nested-result",
      action = {
        type = "area",
        radius = ring[1],
        action_delivery = {type = "instant",
          target_effects = {{type = "damage", damage = {amount = ring[2], type = "explosion"}}}},
      },
    }
  end
  prototype.created_effect = {type = "direct", action_delivery = {type = "instant", target_effects = effects}}
  return prototype
end

data:extend({
  -- 75 at the centre, 5 at 3.5 tiles.
  explosion(shared.explosion_entity, {"medium-explosion", "explosion"}, shared.crash_rings),
  -- Detonating cargo: 265 at the centre, 10 at 5.5 tiles.
  explosion(shared.cargo_explosion_entity, {"big-explosion", "medium-explosion", "explosion"}, shared.cargo_rings),
})

---------------------------------------------------------------------------------------------------
-- Wreck items and repair recipes, one per logistic robot that has an item to place it.

local function icons_of(prototype)
  if prototype.icons then return table.deepcopy(prototype.icons) end
  return {{icon = prototype.icon, icon_size = prototype.icon_size}}
end

local function name_of(item, robot_name)
  return item.localised_name or {"?", {"item-name." .. item.name}, {"entity-name." .. robot_name}}
end

local item_types = defines.prototypes.item
local empty = {}
local placing = {}
local function rank(item, robot)
  if item.name == robot then return 1 end
  return item.type == "item" and 2 or 3
end
local function preferred(item, old, robot)
  if not old then return true end
  local candidate, previous = rank(item, robot), rank(old, robot)
  return candidate < previous or (candidate == previous and item.name < old.name)
end
for kind in pairs(item_types) do
  for _, item in pairs(data.raw[kind] or empty) do
    local robot = item.place_result
    if robot and data.raw["logistic-robot"][robot] and preferred(item, placing[robot], robot) then
      placing[robot] = item
    end
  end
end

-- Only the chosen placing items need producer and unlock indexes.
local makers, unlocked_by = {}, {}
for _, item in pairs(placing) do makers[item.name] = {} end
local function recycling(recipe)
  if recipe.category == "recycling" then return true end
  for _, category in ipairs(recipe.categories or empty) do
    if category == "recycling" then return true end
  end
  return false
end
local signals = settings.startup["paranoidal-recipe-signals-visible"]
local hide_signals = signals and not signals.value
for recipe_name, recipe in pairs(data.raw.recipe) do
  if hide_signals and recipe.hide_from_signal_gui ~= true then recipe.hide_from_signal_gui = true end
  if type(recipe.results) == "table" and not recycling(recipe) then
    for _, product in pairs(recipe.results) do
      local sources = makers[product.name]
      local shared_probability = product.shared_probability
      if sources and (product.type or "item") == "item"
        and (product.independent_probability or product.probability or 1) > 0
        and (not shared_probability or shared_probability.max > shared_probability.min)
        and ((product.amount or product.amount_max or 1) > 0 or (product.extra_count_fraction or 0) > 0) then
        sources[recipe_name] = recipe
        unlocked_by[recipe_name] = unlocked_by[recipe_name] or {}
      end
    end
  end
end
-- Collect speed notes during the unlock pass, but append them only after the
-- repairs. Two technologies can share an effects table: add just one note.
local speed_effects, recorded = {}, {}
for tech_name, technology in pairs(data.raw.technology) do
  local effects = technology.effects
  local speed, noted = false, false
  for _, effect in pairs(effects or empty) do
    if effect.type == "unlock-recipe" then
      local owners = unlocked_by[effect.recipe]
      if owners then owners[#owners + 1] = tech_name end
    elseif effect.type == "worker-robot-speed" then
      speed = true
    elseif effect.type == "nothing" and type(effect.effect_description) == "table"
      and effect.effect_description[1] == "modifier-description.pra-speed-risk" then
      noted = true
    end
  end
  if speed and not noted and not recorded[effects] then
    recorded[effects] = true
    speed_effects[#speed_effects + 1] = effects
  end
end

local robot_names = {}
for robot_name in pairs(placing) do robot_names[#robot_names + 1] = robot_name end
table.sort(robot_names)

local new = {}
for _, robot_name in ipairs(robot_names) do
  local item = placing[robot_name]
  local tier = tonumber(robot_name:match("%-(%d+)$") or "1")
  local pack = data.raw["repair-tool"]["bob-repair-pack-" .. tier] and "bob-repair-pack-" .. tier or "repair-pack"
  local wreck_name = shared.wreck_item_prefix .. robot_name
  local robot_label = name_of(item, robot_name)

  local wreck_icons = icons_of(item)
  wreck_icons[#wreck_icons + 1] = {icon = destroyed_icon, icon_size = 64, scale = 0.25, shift = {8, -8}}
  new[#new + 1] = {
    type = "item",
    name = wreck_name,
    localised_name = {"item-name.pra-wreck", robot_label},
    localised_description = {"item-description.pra-wreck", tostring(shared.repair_packs),
      tostring(math.floor(shared.repair_success * 100 + 0.5))},
    icons = wreck_icons,
    subgroup = item.subgroup,
    order = (item.order or robot_name) .. "-w",
    stack_size = 50,
  }

  local repair_icons = icons_of(item)
  local pack_prototype = data.raw["repair-tool"][pack]
  if pack_prototype then
    for _, layer in ipairs(icons_of(pack_prototype)) do
      layer.scale = (layer.scale or (64 / 2) / (layer.icon_size or 64)) * 0.5
      local shift = layer.shift or {}
      layer.shift = {-8 + (shift[1] or shift.x or 0) * 0.5, 8 + (shift[2] or shift.y or 0) * 0.5}
      repair_icons[#repair_icons + 1] = layer
    end
  end
  local enabled, technologies = false, {}
  for recipe_name, recipe in pairs(makers[item.name]) do
    if recipe.enabled ~= false and not recipe.hidden then enabled = true end
    for _, tech_name in ipairs(unlocked_by[recipe_name]) do technologies[tech_name] = true end
  end
  local recipe_name = shared.repair_recipe_prefix .. robot_name
  new[#new + 1] = {
    type = "recipe",
    name = recipe_name,
    localised_name = {"recipe-name.pra-repair", robot_label},
    localised_description = {"recipe-description.pra-repair",
      tostring(math.floor(shared.repair_success * 100 + 0.5))},
    icons = repair_icons,
    categories = {"crafting"},
    subgroup = item.subgroup,
    order = (item.order or robot_name) .. "-x",
    enabled = enabled,
    hide_from_signal_gui = hide_signals or nil,
    energy_required = shared.repair_time,
    ingredients = {
      {type = "item", name = wreck_name, amount = 1},
      {type = "item", name = pack, amount = shared.repair_packs},
    },
    results = {{type = "item", name = item.name, amount = 1, independent_probability = shared.repair_success}},
    main_product = item.name,
    allow_productivity = false,
    allow_decomposition = false,
    auto_recycle = false,
  }
  local sorted = {}
  for tech_name in pairs(technologies) do sorted[#sorted + 1] = tech_name end
  table.sort(sorted)
  for _, tech_name in ipairs(sorted) do
    table.insert(data.raw.technology[tech_name].effects, {type = "unlock-recipe", recipe = recipe_name})
  end
end
if #new > 0 then data:extend(new) end

---------------------------------------------------------------------------------------------------
-- Classify after creating wrecks: generated items also participate in the name rules.

local function explosive_category(category)
  if type(category) ~= "string" then return false end
  return category:find("rocket", 1, true) or category:find("artillery", 1, true) or category:find("mirv", 1, true)
    or (category:find("shell", 1, true) and not category:find("shotgun", 1, true))
end

local explosive, flammable = {}, {}
local counts = {explosive = 0, flammable = 0}
for item_type in pairs(item_types) do
  for name, item in pairs(data.raw[item_type] or empty) do
    local category = item.ammo_category or (type(item.ammo_type) == "table" and item.ammo_type.category)
    local place = item.place_result
    -- Buildings (except land mines) and guns are never dangerous cargo; seed bombs only plant trees.
    local mine = place and data.raw["land-mine"] and data.raw["land-mine"][place] and name:find("mine", 1, true)
    local cargo = item_type ~= "gun" and (not place or mine) and not name:find("seed", 1, true)
    local is_explosive = cargo and (mine or name:find("explosive", 1, true) or name:find("grenade", 1, true)
      or name:find("atomic", 1, true) or (item_type == "ammo" and explosive_category(category)))
    -- Factorio 2.1: fuel_categories (list) instead of fuel_category
    local chemical = false
    if cargo and item.fuel_value and item.fuel_categories then
      for _, c in pairs(item.fuel_categories) do
        if c == "chemical" then chemical = true; break end
      end
    end
    local is_flammable = cargo and ((chemical and item.fuel_value
        and util.parse_energy(item.fuel_value) >= shared.flammable_fuel_value)
      or (item_type == "ammo" and category == "flamethrower")
      or name:find("napalm", 1, true) or name:find("incendiary", 1, true))
    if is_explosive then
      explosive[name] = true
      counts.explosive = counts.explosive + 1
    elseif is_flammable then
      flammable[name] = true
      counts.flammable = counts.flammable + 1
    end
  end
end
data:extend({{type = "mod-data", name = shared.cargo_data, data = {explosive = explosive, flammable = flammable}}})
log(("paranoidal-robot-attrition: wreck items %d, explosive cargo %d, flammable cargo %d")
  :format(#robot_names, counts.explosive, counts.flammable))

---------------------------------------------------------------------------------------------------
-- Robot speed research also raises the crash risk: say so in its tooltip.

for _, effects in ipairs(speed_effects) do
  table.insert(effects, {type = "nothing", icon = robot_icon,
    effect_description = {"modifier-description.pra-speed-risk"}})
end
