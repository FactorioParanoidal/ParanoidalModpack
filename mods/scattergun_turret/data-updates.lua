local function add_effect(name, effect)
  local tech = data.raw.technology[name]
  if not tech then return end
  for _, current in ipairs(tech.effects or {}) do
    if current.type == effect.type and current.turret_id == effect.turret_id and current.recipe == effect.recipe then
      return
    end
  end
  tech.effects = table.deepcopy(tech.effects or {})
  tech.effects[#tech.effects + 1] = effect
end

local scattergun = "w93-scattergun-turret"
if data.raw["ammo-turret"][scattergun] then
  local late = not mods["space-age"] and {[6] = 0.4, [7] = 0.7} or {}
  for level = 2, 7 do
    add_effect("physical-projectile-damage-" .. level, {
      type = "turret-attack", turret_id = scattergun, modifier = late[level] or 0.2,
    })
  end
end
if data.raw.recipe["w93-uranium-shotgun-shell"] then
  add_effect("uranium-ammo", {type = "unlock-recipe", recipe = "w93-uranium-shotgun-shell"})
end

local function projectile_mask()
  return {layers = {object = true, player = true, train = true, trigger_target = true}}
end

local function list(value)
  if not value then return {} end
  return value.type and {value} or value
end

-- Only the primary shell delivery changes. A separate marker, nested
-- explosion or alternate weapon action may have its own range and target.
local function shell(prefix, explosive)
  local ammo = data.raw.ammo[prefix .. "cannon-shell"]
  local name = prefix .. "cannon-projectile"
  local projectile = data.raw.projectile[name]
  if not (ammo and ammo.ammo_type and projectile) then return end
  local types = table.deepcopy(ammo.ammo_type)
  for _, form in ipairs(types[1] and types or {types}) do
    for _, action in ipairs(list(form.action)) do
      for _, delivery in ipairs(list(action.action_delivery)) do
        if delivery.type == "projectile" and delivery.projectile == name then
          form.target_type = "position"
          delivery.max_range = nil
          if not explosive then
            delivery.direction_deviation, delivery.range_deviation = nil, nil
          end
        end
      end
    end
  end
  ammo.ammo_type = types
  projectile.force_condition = "not-same"
  projectile.hit_collision_mask = projectile_mask()
  if not explosive then projectile.direction_only = false end
end

shell("", false)
shell("explosive-", true)
shell("uranium-", false)
shell("explosive-uranium-", true)
for _, name in ipairs({"shotgun-pellet", "piercing-shotgun-pellet"}) do
  local pellet = data.raw.projectile[name]
  if pellet then pellet.hit_collision_mask = projectile_mask() end
end
local flame = data.raw["fluid-turret"]["flamethrower-turret"]
if flame and flame.attack_parameters then
  flame.attack_parameters = table.deepcopy(flame.attack_parameters)
  flame.attack_parameters.fluid_consumption = 2
end

if settings.startup["enable-pretargeting"].value then
  local function prepare(kind, family, front, back)
    local name = "w93-" .. family .. "-turret"
    local turrets = data.raw[kind]
    if turrets[name] then turrets[name].prepare_range = front end
    if turrets[name .. "2"] then turrets[name .. "2"].prepare_range = back end
  end
  prepare("ammo-turret", "hmg", 35, 40)
  prepare("ammo-turret", "gatling", 40, 45)
  prepare("ammo-turret", "lcannon", 50, 55)
  prepare("ammo-turret", "dcannon", 65, 70)
  prepare("ammo-turret", "hcannon", 80, 85)
  prepare("ammo-turret", "rocket", 95, 100)
  prepare("electric-turret", "plaser", 45, 50)
  prepare("electric-turret", "tlaser", 60, 65)
  prepare("electric-turret", "beam", 35, 55)
end

if mods["space-age"] then
  local function research(family, prerequisites, packs, count)
    local tech = data.raw.technology["w93-modular-turrets-" .. family]
    if not tech then return end
    if prerequisites then tech.prerequisites = prerequisites end
    if packs and tech.unit then
      local unit = table.deepcopy(tech.unit)
      unit.ingredients = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}}
      for _, pack in ipairs(packs) do unit.ingredients[#unit.ingredients + 1] = {pack .. "-science-pack", 1} end
      if count then unit.count, unit.count_formula = count, nil end
      tech.unit = unit
    end
  end
  local function weapon(family, ingredients)
    local recipe = data.raw.recipe["w93-modular-gun-" .. family]
    if recipe then recipe.ingredients = ingredients end
  end
  research("dcannon", {"w93-modular-turrets-lcannon", "military-4", "speed-module"},
    {"military", "chemical", "utility"}, 500)
  research("hcannon", {"w93-modular-turrets-lcannon", "military-3", "metallurgic-science-pack"},
    {"military", "chemical", "space", "metallurgic"}, 500)
  weapon("hcannon", {
    {type = "item", name = "low-density-structure", amount = 2},
    {type = "item", name = "tungsten-plate", amount = 5},
    {type = "item", name = "advanced-circuit", amount = 2},
    {type = "fluid", name = "lubricant", amount = 50},
  })
  local pulse = {"w93-modular-turrets", "military-3", "laser", "speed-module", "space-science-pack"}
  if mods["SpaceAgeWithoutSpace"] then pulse[#pulse + 1] = "tungsten-carbide" end
  research("plaser", pulse, {"military", "chemical", "space"})
  weapon("plaser", {
    {type = "item", name = "carbon", amount = 10},
    {type = "item", name = "electronic-circuit", amount = 5},
    {type = "item", name = "battery", amount = 10},
    {type = "item", name = "speed-module", amount = 1},
  })
  research("tlaser", {"w93-modular-turrets-plaser", "efficiency-module-2", "electromagnetic-science-pack"},
    {"military", "chemical", "space", "electromagnetic"})
  weapon("tlaser", {
    {type = "item", name = "plastic-bar", amount = 10},
    {type = "item", name = "supercapacitor", amount = 5},
    {type = "item", name = "efficiency-module-2", amount = 1},
  })
  research("beam", {"w93-modular-turrets", "military-4", "laser", "nuclear-power"})
  research("radar", nil, {"chemical", "utility", "space"})
end
