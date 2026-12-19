-- Enemy-only copies. Never mutate the source gun, ammo or energy source.
function mf_fake_human_add_turrets(base_name, damage, health)
  local batch = {}
  local function add(kind, id, electric)
    local source = data.raw[kind] and data.raw[kind][id]
    local name = base_name .. '_' .. id
    if not source or data.raw[kind][name] then return end
    local turret = table.deepcopy(source)
    turret.name, turret.hidden = name, true
    turret.max_health = turret.max_health * health
    local attack = turret.attack_parameters
    if electric then
      local ammo = attack.ammo_type
      if ammo then
        if ammo[1] then
          for _, variant in ipairs(ammo) do variant.energy_consumption = '0kJ' end
        else ammo.energy_consumption = '0kJ' end
      end
      attack.damage_modifier = 3 * damage
      turret.energy_source = {type = 'void'}
    else
      attack.ammo_consumption_modifier = 0
      attack.damage_modifier = 2 * damage
    end
    batch[#batch+1] = turret
  end
  add('ammo-turret', 'gun-turret', false)
  add('ammo-turret', 'railgun-turret', false)
  add('ammo-turret', 'rocket-turret', false)
  add('electric-turret', 'laser-turret', true)
  add('electric-turret', 'tesla-turret', true)
  if #batch > 0 then data:extend(batch) end
end
