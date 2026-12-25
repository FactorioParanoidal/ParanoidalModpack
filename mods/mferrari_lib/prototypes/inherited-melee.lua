-- The optional enemy packs start from an existing attack. Keep its deliveries,
-- source effects and any extra triggers, including the wriggler's second hit.
local melee = {}

local function list(value)
  if not value then return {} end
  if value.type then return {value} end
  return value
end

function melee.upgrade(attack, damage, splash, radius)
  local ammo = attack.ammo_type
  local actions = list(ammo.action)
  local pending = table.deepcopy(damage)
  for _, action in ipairs(actions) do
    if action.type == 'direct' then
      for _, delivery in ipairs(list(action.action_delivery)) do
        for _, effect in ipairs(list(delivery.target_effects)) do
          if effect.type == 'damage' and pending[effect.damage.type] then
            effect.damage.amount = pending[effect.damage.type]
            pending[effect.damage.type] = nil
          end
        end
      end
    end
  end
  -- A Trigger is a single action OR an array of actions. A numeric entry in
  -- AmmoType (or in the direct action itself) isn't another attack.
  actions[#actions+1] = {
    type = 'area', radius = radius, force = 'enemy', ignore_collision_condition = true,
    action_delivery = {type = 'instant', target_effects = {
      {type = 'damage', damage = {amount = splash, type = 'physical'}},
      {
        type = 'create-particle', repeat_count = 5, particle_name = 'explosion-remnants-particle',
        initial_height = 0.5, speed_from_center = 0.08, speed_from_center_deviation = 0.15,
        initial_vertical_speed = 0.08, initial_vertical_speed_deviation = 0.15,
        offset_deviation = {{-0.2, -0.2}, {0.2, 0.2}}
      }
    }}
  }
  ammo.action = actions
end

function melee.resistances(level, undead)
  local base = 20 + 2*level
  return {
    {type = 'physical', decrease = level, percent = base},
    {type = 'explosion', decrease = level, percent = base},
    {type = 'laser', percent = base + 50},
    {type = 'impact', percent = base},
    {type = 'fire', percent = -50 - level},
    {type = 'electric', percent = base + (undead and 50 or 30)},
    {type = 'poison', percent = undead and 100 or base + 30},
    {type = 'acid', percent = undead and 100 or base + 30}
  }
end

function melee.register(unit, scale, corpse_label)
  local original = type(unit.corpse) == 'string' and data.raw.corpse[unit.corpse]
  if not original then
    data:extend({unit})
    return
  end
  local corpse = table.deepcopy(original)
  corpse.name = unit.name .. '-corpse'
  corpse.localised_name = corpse_label
  hack_scale(corpse, scale)
  unit.corpse = corpse.name
  data:extend({unit, corpse})
end

return melee
