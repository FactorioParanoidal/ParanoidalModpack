-- Unit helpers shared by the boss and fake-human generators.
local sounds = require('__base__/prototypes/entity/sounds')
require('__base__/prototypes/entity/biter-animations')
JB_Functions = JB_Functions or {}

function call_radius(name, radius)
  local turret = data.raw.turret[name]
  if turret then turret.call_for_help_radius = radius end
end

function pollution_attack(name, amount)
  local unit = data.raw.unit[name]
  if unit then
    local costs = table.deepcopy(unit.absorptions_to_join_attack or {})
    costs.pollution = amount
    unit.absorptions_to_join_attack = costs
  end
end

-- Use the current sheets and alignment, keeping the old shadowless interface.
function biter_run_animation(scale, tint1, tint2)
  local animation = biterrunanimation(scale, tint1, tint2)
  for i = #animation.layers, 1, -1 do
    if animation.layers[i].draw_as_shadow then table.remove(animation.layers, i) end
  end
  return animation
end

local function melee(options, effects)
  return {
    type = 'projectile', range = options.range, cooldown = options.cooldown,
    damage_modifier = options.damage_modifier or 1, ammo_category = 'melee',
    ammo_type = {
      target_type = 'entity',
      action = {type = 'direct', action_delivery = {type = 'instant', target_effects = effects}}
    },
    sound = sounds.biter_roars(options.roarvolume or options.sound or 1),
    animation = biterattackanimation(options.scale, options.tint1, options.tint2)
  }
end

local function damage(amount, kind)
  return {type = 'damage', damage = {amount = amount, type = kind}}
end

function Biter_Melee_Single_Attack(options)
  return melee(options, damage(options.damage_amount_1, options.damage_type_1))
end

function Biter_Melee_Double_Attack(options)
  return melee(options, {
    damage(options.damage_amount_1, options.damage_type_1),
    damage(options.damage_amount_2, options.damage_type_2)
  })
end

-- A flat decrease and a percent may share one entry. Use a private list so
-- a write on a derived unit cannot modify its source or another variant.
local function prepare(unit)
  local entries, index = {}, {}
  for i, original in ipairs(unit.resistances or {}) do
    local entry = table.deepcopy(original)
    entries[i], index[entry.type] = entry, entry
  end
  unit.resistances = entries
  return entries, index
end

local function apply(entries, index, kind, amount, weakness)
  local entry = index[kind]
  if not entry then
    entry = {type = kind}
    entries[#entries + 1], index[kind] = entry, entry
  end
  if kind == weakness then
    -- Explicit weakness overrides the positive minimum installed earlier.
    entry.percent = math.min(entry.percent or 0, -math.abs(amount))
  elseif entry.percent == nil or entry.percent < amount then
    entry.percent = amount
  end
end

local function add(unit, kind, amount, weakness)
  local entries, index = prepare(unit)
  apply(entries, index, kind, amount, weakness)
end

function JB_Functions.add_immunity(unit, kind, amount)
  add(unit, kind, amount)
end

function JB_Functions.add_immunity_only_to_entities_with_res(unit, kind, amount)
  if unit.resistances then add(unit, kind, amount) end
end

function JB_Functions.remove_immunity(unit, kind)
  if not unit.resistances then return end
  local entries = {}
  for _, r in ipairs(unit.resistances) do
    if r.type ~= kind then entries[#entries + 1] = r end
  end
  unit.resistances = entries
end

function JB_Functions.Add_Damage_Resists(kind, units, percent, weakness)
  if not data.raw['damage-type'][kind] then return end
  for _, unit in pairs(units) do add(unit, kind, percent, weakness) end
end

function JB_Functions.Add_ALL_Damage_Resists_to_Unit_type(unit, percent, weakness)
  local entries, index = prepare(unit)
  for kind in pairs(data.raw['damage-type']) do apply(entries, index, kind, percent, weakness) end
end

function JB_Functions.Add_ALL_Damage_Resists(units, percent, weakness)
  if not units then return end
  for _, unit in pairs(units) do
    JB_Functions.Add_ALL_Damage_Resists_to_Unit_type(unit, percent, weakness)
  end
end
